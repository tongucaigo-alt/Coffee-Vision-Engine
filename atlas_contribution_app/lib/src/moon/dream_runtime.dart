import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../ai/ai_bundled.dart';
import '../ai/ai_client.dart' show AiCancellation;
import '../ai/ai_contract.dart';
import '../ai/ai_runtime.dart';
import '../ai/ai_transport.dart';
import 'dream_store.dart';

typedef DreamGenerate = Future<String> Function(DreamEntry, AiCancellation);

class DreamAiClient {
  DreamAiClient(
    String raw, {
    AiTransport? transport,
    this.pollInterval = const Duration(seconds: 3),
  }) : prompt = Map<String, dynamic>.from(jsonDecode(raw) as Map),
       hash = sha256.convert(utf8.encode(raw)).toString(),
       transport = transport ?? AiTransport();
  final Map<String, dynamic> prompt;
  final String hash;
  final AiTransport transport;
  final Duration pollInterval;
  Future<String> generate(
    DreamEntry entry,
    AiProfile profile,
    String key,
    AiCancellation cancellation,
  ) async {
    cancellation.check();
    if (key.isEmpty) {
      throw const AiFailure(
        'Rüya yorum bağlantısı hazır değil. Rüyan telefonda korunuyor.',
      );
    }
    final context = {
      'version': 'atlas-dream-context-v1',
      'language': 'tr',
      'text': entry.text,
    };
    final watch = Stopwatch()..start();
    HttpClient? active;
    String? jobId;
    cancellation.remoteCancel = () async {
      active?.close(force: true);
      if (jobId != null) {
        try {
          await transport.request(
            profile,
            'DELETE',
            '/api/ai/v1/jobs/$jobId',
            key,
          );
        } catch (_) {
          /* No retry. */
        }
      }
    };
    Future<Map<String, dynamic>> request(
      String method,
      String suffix, {
      Map<String, dynamic>? body,
      Map<String, String> headers = const {},
    }) {
      cancellation.check();
      final remaining = 180000 - watch.elapsedMilliseconds;
      if (remaining <= 0) {
        throw const AiFailure(
          'Rüya yorumu beklenirken süre doldu. Rüyan korunuyor.',
        );
      }
      return transport.request(
        profile,
        method,
        suffix,
        key,
        body: body,
        headers: headers,
        timeout: Duration(
          milliseconds: profile.provider == AiProvider.atlas
              ? remaining.clamp(1, 10000)
              : remaining,
        ),
        onClient: (client) {
          active = client;
          if (cancellation.cancelled) client.close(force: true);
        },
      );
    }

    try {
      if (profile.provider == AiProvider.atlas) {
        final caps = await request('GET', '/api/ai/v1/capabilities');
        final dream = caps['dream'];
        if (caps['available'] != true ||
            dream is! Map ||
            dream['promptVersion'] != prompt['version'] ||
            dream['promptHash'] != hash) {
          throw const AiFailure(
            'Bu bağlantıda rüya yorumu henüz hazır değil. Rüyan telefonda korunuyor.',
          );
        }
        final job = await request(
          'POST',
          '/api/ai/v1/jobs',
          body: {
            'context': context,
            'modelAlias': profile.model,
            'promptVersion': prompt['version'],
            'generationLimits': {
              'maxAttempts': 1,
              'maxDurationMs': (180000 - watch.elapsedMilliseconds).clamp(
                1,
                180000,
              ),
            },
          },
          headers: {'Idempotency-Key': entry.attemptId!},
        );
        jobId = job['jobId'] as String;
        while (true) {
          cancellation.check();
          final status = await request('GET', '/api/ai/v1/jobs/$jobId');
          if (status['serverInstanceId'] != job['serverInstanceId']) {
            throw const AiFailure(
              'Yorum bağlantısı yeniden başladı. Rüyan korunuyor.',
            );
          }
          if (status['state'] == 'completed') {
            return _validate((status['result'] as Map?)?['text']);
          }
          if (['cancelled', 'failed'].contains(status['state'])) {
            throw const AiFailure(
              'Rüya yorumu tamamlanamadı. Rüyan korunuyor; istersen yeniden deneyebilirsin.',
            );
          }
          await Future<void>.delayed(pollInterval);
        }
      }
      final instant = usesKimiInstant(profile);
      final response = await request(
        'POST',
        '/chat/completions',
        body: {
          'model': profile.model,
          'stream': false,
          if (instant) 'thinking': {'type': 'disabled'},
          'temperature': prompt['temperature'],
          'max_tokens': prompt['maxTokens'],
          'messages': [
            {'role': 'system', 'content': prompt['system']},
            {
              'role': 'user',
              'content':
                  '${jsonEncode(context)}${profile.noThink && !instant ? '\n/no_think' : ''}',
            },
          ],
        },
      );
      cancellation.check();
      final choices = response['choices'];
      if (choices is! List ||
          choices.isEmpty ||
          choices.first is! Map ||
          choices.first['finish_reason'] != 'stop') {
        throw const AiFailure('Rüya yorumu tamamlanmadı. Rüyan korunuyor.');
      }
      return _validate((choices.first['message'] as Map?)?['content']);
    } finally {
      cancellation.remoteCancel = null;
    }
  }

  String _validate(dynamic value) {
    if (value is! String ||
        value.trim().length < 80 ||
        value.length > 12000 ||
        RegExp(
          r'<\/?think|```|\b(system|assistant|analysis|reasoning)\s*:',
          caseSensitive: false,
        ).hasMatch(value)) {
      throw const AiFailure(
        'Rüya yanıtı sunulabilecek biçimde değil. Rüyan korunuyor.',
      );
    }
    return value.trim();
  }
}

class DreamRuntime extends ChangeNotifier {
  DreamRuntime({required this.store, required this.generateReading});
  final DreamStore store;
  final DreamGenerate generateReading;
  final Map<String, ({AiCancellation cancellation, String attempt})> _active =
      {};
  bool _closed = false;
  bool busy(String id) => _active.containsKey(id);
  static Future<DreamRuntime> create(Directory directory, AiRuntime? ai) async {
    final store = DreamStore(directory);
    await store.recover();
    final client = DreamAiClient(
      await rootBundle.loadString('assets/dream-prompt-v1.json'),
    );
    return DreamRuntime(
      store: store,
      generateReading: (entry, cancellation) async {
        if (ai == null) {
          throw const AiFailure(
            'Rüya yorum bağlantısı bu sürümde hazır değil. Rüyanı ücretsiz kaydedebilirsin.',
          );
        }
        final profile = (await ai.store.profiles())
            .where((p) => !playTestEnabled || p.provider == AiProvider.atlas)
            .firstOrNull;
        cancellation.check();
        if (profile == null) {
          throw const AiFailure(
            'Rüya yorum bağlantısı henüz ayarlanmadı. Rüyan korunuyor.',
          );
        }
        final key = await ai.key(profile);
        cancellation.check();
        return client.generate(entry, profile, key, cancellation);
      },
    );
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }

  Future<void> generate(String id) async {
    if (busy(id) || _closed) return;
    final cancellation = AiCancellation();
    final attempt = const Uuid().v4();
    _active[id] = (cancellation: cancellation, attempt: attempt);
    _notify();
    var persisted = false;
    try {
      final entry = await store.begin(id, attempt);
      persisted = true;
      cancellation.check();
      _notify();
      final text = await generateReading(entry, cancellation);
      cancellation.check();
      await store.finish(id, attempt, 'completed', text: text);
    } catch (error) {
      if (!persisted) rethrow;
      await store.finish(
        id,
        attempt,
        cancellation.cancelled ? 'cancelled' : 'failed',
        error: cancellation.cancelled
            ? 'Yorum iptal edildi. Rüyan telefonda korunuyor.'
            : error is AiFailure
            ? error.message
            : 'Yorum tamamlanamadı. Rüyan telefonda korunuyor.',
      );
    } finally {
      _active.remove(id);
      _notify();
    }
  }

  Future<void> cancel(String id) async {
    final active = _active[id];
    if (active == null) return;
    // Persist cancellation before waiting for a potentially unreachable server.
    active.cancellation.cancelled = true;
    await store.finish(
      id,
      active.attempt,
      'cancelled',
      error: 'Yorum iptal edildi. Rüyan telefonda korunuyor.',
    );
    _notify();
    unawaited(active.cancellation.cancel().catchError((Object _) {}));
  }

  @override
  void dispose() {
    _closed = true;
    for (final id in _active.keys.toList()) {
      unawaited(cancel(id).catchError((Object _) {}));
    }
    super.dispose();
  }
}
