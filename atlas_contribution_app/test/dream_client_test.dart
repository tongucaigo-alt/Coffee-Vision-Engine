import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/src/ai/ai_client.dart';
import 'package:atlas_contribution_app/src/ai/ai_contract.dart';
import 'package:atlas_contribution_app/src/ai/ai_transport.dart';
import 'package:atlas_contribution_app/src/moon/dream_runtime.dart';
import 'package:atlas_contribution_app/src/moon/dream_store.dart';

class CaptureTransport extends AiTransport {
  int calls = 0;
  Map<String, dynamic>? sent;
  bool fail = false;
  @override
  Future<Map<String, dynamic>> request(
    AiProfile profile,
    String method,
    String suffix,
    String key, {
    Map<String, dynamic>? body,
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 10),
    void Function(HttpClient)? onClient,
  }) async {
    calls++;
    sent = body;
    if (fail) throw const AiFailure('Sentetik bağlantı hatası');
    return {
      'choices': [
        {
          'finish_reason': 'stop',
          'message': {
            'content':
                'Rüyandaki sentetik kapı, yeni bir bakış açısına dair düşünme daveti sunabilir. Bu bir kehanet değil, öz değerlendirme alanıdır.',
          },
        },
      ],
    };
  }
}

void main() {
  const entry = DreamEntry(
    id: 'synthetic',
    day: '2026-11-13',
    createdAt: '2026-11-13T08:00:00Z',
    text: 'Sentetik kapı rüyası',
    note: 'Gönderilmeyecek kişisel not',
    attemptId: 'attempt',
    state: 'running',
  );
  const profile = AiProfile(
    id: 'synthetic',
    name: 'Test',
    url: 'https://example.invalid/v1',
    model: 'test',
    provider: AiProvider.direct,
  );
  test(
    'explicit dream interpretation sends only dream text, separate Turkish prompt and one attempt',
    () async {
      final transport = CaptureTransport();
      final raw = File('assets/dream-prompt-v1.json').readAsStringSync();
      final client = DreamAiClient(raw, transport: transport);
      await client.generate(entry, profile, 'synthetic', AiCancellation());
      expect(transport.calls, 1);
      final messages = transport.sent!['messages'] as List;
      expect(messages.first['content'], jsonDecode(raw)['system']);
      final user = (messages.last['content'] as String)
          .split('\n/no_think')
          .first;
      expect(jsonDecode(user), {
        'version': 'atlas-dream-context-v1',
        'language': 'tr',
        'text': entry.text,
      });
      expect(jsonEncode(transport.sent), isNot(contains(entry.note)));
      expect(jsonEncode(transport.sent), isNot(contains(entry.createdAt)));
      transport.fail = true;
      await expectLater(
        client.generate(entry, profile, 'synthetic', AiCancellation()),
        throwsA(isA<AiFailure>()),
      );
      expect(transport.calls, 2);
      final cancelled = AiCancellation()..cancelled = true;
      await expectLater(
        client.generate(entry, profile, 'synthetic', cancelled),
        throwsA(isA<AiFailure>()),
      );
      expect(transport.calls, 2);
    },
  );
}
