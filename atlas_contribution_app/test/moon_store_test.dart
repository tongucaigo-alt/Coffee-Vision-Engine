import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/src/ai/ai_contract.dart';
import 'package:atlas_contribution_app/src/ai/ai_transport.dart';
import 'package:atlas_contribution_app/src/moon/dream_store.dart';
import 'package:atlas_contribution_app/src/moon/dream_runtime.dart';
import 'package:atlas_contribution_app/src/moon/horoscope.dart';
import 'package:atlas_contribution_app/src/user_profile_store.dart';
import 'package:atlas_contribution_app/src/ai/ai_store.dart';
import 'package:atlas_contribution_app/src/note_failure.dart';
import 'package:atlas_contribution_app/src/tarot/tarot_store.dart';
import 'package:atlas_contribution_app/src/tarot/tarot_models.dart';
import 'tarot_test.dart' show fixture;

void main() {
  late Directory temp;
  late DreamStore store;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('atlas-moon-test-');
    store = DreamStore(Directory('${temp.path}/dream'));
  });
  tearDown(() async {
    await temp.delete(recursive: true);
  });
  test(
    'same day multiple dreams, durable IDs, reopen, concurrent editors without generation',
    () async {
      final other = DreamStore(store.directory);
      await Future.wait([
        store.save('İlk sentetik rüya', DateTime(2026, 11, 13), id: 'one'),
        other.save('İkinci sentetik rüya', DateTime(2026, 11, 13), id: 'two'),
      ]);
      await store.save('Tekrar dokunma', DateTime(2026, 11, 13), id: 'one');
      final entries = await other.entries();
      expect(entries.length, 2);
      expect(entries.every((e) => e.day == '2026-11-13'), true);
      expect((await store.get('one'))!.text, 'İlk sentetik rüya');
      expect(entries.every((e) => e.interpretation == null), true);
    },
  );
  test(
    'double request, cancellation and a late success preserve original dream',
    () async {
      final entry = await store.save('Sentetik rüya', DateTime(2026, 11, 13));
      final response = Completer<String>();
      final started = Completer<void>();
      var calls = 0;
      final runtime = DreamRuntime(
        store: store,
        generateReading: (_, cancel) {
          calls++;
          started.complete();
          return response.future;
        },
      );
      final active = runtime.generate(entry.id);
      await started.future;
      await runtime.generate(entry.id);
      expect(calls, 1);
      await runtime.cancel(entry.id);
      response.complete('Geç yanıt');
      await active;
      final saved = (await store.get(entry.id))!;
      expect(saved.state, 'cancelled');
      expect(saved.text, entry.text);
      expect(saved.interpretation, null);
      runtime.dispose();
    },
  );
  test(
    'failure and cold recovery never resubmit, completed dream cannot regenerate',
    () async {
      final entry = await store.save('Sentetik rüya', DateTime(2026, 11, 13));
      var calls = 0;
      final runtime = DreamRuntime(
        store: store,
        generateReading: (_, cancel) async {
          calls++;
          throw StateError('synthetic');
        },
      );
      await runtime.generate(entry.id);
      expect(calls, 1);
      expect((await store.get(entry.id))!.state, 'failed');
      await store.begin(entry.id, 'interrupted');
      await store.recover();
      expect(calls, 1);
      expect((await store.get(entry.id))!.state, 'interrupted');
      await store.begin(entry.id, 'done');
      await store.finish(entry.id, 'done', 'completed', text: 'Sentetik yorum');
      await expectLater(runtime.generate(entry.id), throwsStateError);
      expect(calls, 1);
      runtime.dispose();
    },
  );
  test(
    'malformed store and disk failure never replace existing data',
    () async {
      await store.directory.create(recursive: true);
      final file = File('${store.directory.path}/state.json');
      await file.writeAsString('{broken');
      await expectLater(
        store.save('Yeni', DateTime(2026, 11, 13)),
        throwsFormatException,
      );
      expect(await file.readAsString(), '{broken');
      await file.writeAsString(jsonEncode({'version': 1, 'entries': []}));
      await Directory('${store.directory.path}/state.pending').create();
      await expectLater(
        store.save('Yeni', DateTime(2026, 11, 13)),
        throwsA(isA<FileSystemException>()),
      );
      expect(await store.entries(), isEmpty);
    },
  );
  test(
    'dream note and star are atomic at 20, editing a star costs no slot, deletion leaves star',
    () async {
      for (var i = 0; i < 21; i++) {
        final entry = await store.save(
          'Sentetik $i',
          DateTime(2026, 11, 13),
          id: 'd$i',
        );
        await store.begin(entry.id, 'a$i');
        await store.finish(entry.id, 'a$i', 'completed', text: 'Yorum $i');
        if (i < 20) await store.saveNote(entry.id, 'Not $i');
      }
      await expectLater(
        store.saveNote('d20', 'Korunacak metin'),
        throwsA(isA<NoteStarLimit>()),
      );
      expect((await store.get('d20'))!.note, '');
      expect((await store.get('d20'))!.starred, false);
      await store.saveNote('d0', 'Düzenlenmiş');
      await store.saveNote('d0', '');
      expect((await store.get('d0'))!.starred, true);
      await store.setStarred('d1', false);
      await store.saveNote('d20', 'Korunacak metin');
      final reopened = (await DreamStore(store.directory).get('d20'))!;
      expect(reopened.starred, true);
      expect(reopened.note, 'Korunacak metin');
    },
  );
  test(
    'coffee legacy results keep identity, star limit and note deletion does not delete fortune',
    () async {
      final ai = AiStore(Directory('${temp.path}/ai'));
      await ai.change((data) {
        data['results'] = [
          for (var i = 0; i < 21; i++)
            {
              'id': 'r$i',
              'sessionId': 's$i',
              'state': 'completed',
              'answers': [
                {'text': 'Yorum $i'},
              ],
            },
        ];
        data['starredResultIds'] = [for (var i = 0; i < 20; i++) 'r$i'];
      });
      await expectLater(
        ai.saveNote('r20', 'Sakla'),
        throwsA(isA<NoteStarLimit>()),
      );
      await ai.saveNote('r0', 'Not');
      await ai.saveNote('r0', '');
      expect(await ai.starredIds(), contains('r0'));
      expect((await ai.read())['results'].length, 21);
      await ai.setStarred('r1', false);
      await ai.saveNote('r20', 'Sakla');
      await ai.markNotePromptSeen('r20');
      final stale = Map<String, dynamic>.from((await ai.results('s20')).single);
      stale['personalNote'] = 'Eski metin';
      stale['notePromptSeen'] = false;
      await ai.saveResult(stale);
      expect((await ai.results('s20')).single['personalNote'], 'Sakla');
      expect((await ai.results('s20')).single['notePromptSeen'], true);
      expect(await ai.starredIds(), hasLength(20));
    },
  );
  test(
    'Tarot legacy draws roundtrip and note transaction survives limit and reopen',
    () async {
      final tarot = TarotStore(Directory('${temp.path}/tarot'));
      await tarot.directory.create(recursive: true);
      await File('${tarot.directory.path}/state.json').writeAsString(
        jsonEncode({
          'version': 1,
          'deletedDailyDays': [],
          'draws': [
            for (var i = 0; i < 21; i++)
              fixture(id: 't$i')
                  .copy(
                    starred: i < 20,
                    result: const TarotResult(
                      state: TarotResultState.completed,
                      text: 'Sentetik yorum',
                    ),
                  )
                  .toJson()
                ..remove('personalNote')
                ..remove('notePromptSeen'),
          ],
        }),
      );
      expect((await tarot.get('t0'))!.personalNote, '');
      await expectLater(
        tarot.saveNote('t20', 'Sakla'),
        throwsA(isA<NoteStarLimit>()),
      );
      await tarot.saveNote('t0', 'Not');
      await tarot.saveNote('t0', '');
      expect((await tarot.get('t0'))!.starred, true);
      await tarot.star('t1', false);
      await tarot.saveNote('t20', 'Sakla');
      expect(
        (await TarotStore(tarot.directory).get('t20'))!.personalNote,
        'Sakla',
      );
      expect((await tarot.draws()).where((d) => d.starred), hasLength(20));
    },
  );
  test(
    'Istanbul rollover, one cache per sign/day and no stale fallback',
    () async {
      var clock = DateTime.utc(2026, 11, 12, 21);
      var calls = 0;
      var offline = false;
      expect(horoscopeDay(clock), '2026-11-13');
      expect(
        horoscopeDay(clock.subtract(const Duration(milliseconds: 1))),
        '2026-11-12',
      );
      final service = HoroscopeService(
        Directory('${temp.path}/horoscope'),
        now: () => clock,
        fetch: (sign) async {
          calls++;
          if (offline) throw const SocketException('synthetic');
          return {
            'version': 1,
            'day': horoscopeDay(clock),
            'timeZone': 'Europe/Istanbul',
            'sign': sign.name,
            'text': 'Bugünün sentetik yorumu',
          };
        },
      );
      final first = await service.today(ZodiacSign.aries);
      offline = true;
      expect((await service.today(ZodiacSign.aries)).text, first.text);
      expect(calls, 1);
      clock = clock.add(const Duration(days: 1));
      await expectLater(
        service.today(ZodiacSign.aries),
        throwsA(isA<SocketException>()),
      );
      expect(await service.cached(ZodiacSign.aries), null);
      offline = false;
      await service.today(ZodiacSign.aries);
      expect(calls, 3);
    },
  );
  test(
    'service rejects wrong sign, yesterday and invalid publication zone',
    () async {
      for (final patch in [
        {'sign': 'leo'},
        {'day': '2026-11-12'},
        {'timeZone': 'UTC'},
      ]) {
        final service = HoroscopeService(
          Directory('${temp.path}/bad'),
          now: () => DateTime.utc(2026, 11, 13, 8),
          fetch: (_) async => {
            'version': 1,
            'day': '2026-11-13',
            'timeZone': 'Europe/Istanbul',
            'sign': 'aries',
            'text': 'Sentetik',
            ...patch,
          },
        );
        await expectLater(
          service.today(ZodiacSign.aries),
          throwsFormatException,
        );
        expect(await service.cached(ZodiacSign.aries), null);
      }
    },
  );
  test('503 exposes only the requested publication reasons', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var body = jsonEncode({'error': 'today_horoscope_unavailable'});
    server.listen((request) async {
      expect(request.method, 'GET');
      expect(request.uri.path, '/api/ai/v1/horoscopes/aries');
      request.response
        ..statusCode = HttpStatus.serviceUnavailable
        ..write(body);
      await request.response.close();
    });
    final profile = AiProfile(
      id: 'synthetic',
      name: 'Atlas',
      url: 'http://192.168.10.1:${server.port}',
      model: 'atlas',
      provider: AiProvider.atlas,
    );
    HttpClient loopbackClient() =>
        HttpClient()
          ..connectionFactory = (_, _, _) =>
              Socket.startConnect(InternetAddress.loopbackIPv4, server.port);
    final transport = AiTransport(
      allowLan: true,
      createHttpClient: loopbackClient,
      serviceUnavailableReasons: const {'today_horoscope_unavailable'},
    );
    Future<Map<String, dynamic>> read(AiTransport client) => client.request(
      profile,
      'GET',
      '/api/ai/v1/horoscopes/aries',
      'synthetic',
    );
    await expectLater(
      read(transport),
      throwsA(
        isA<AiFailure>().having(
          (failure) => failure.reason,
          'reason',
          'today_horoscope_unavailable',
        ),
      ),
    );
    await expectLater(
      read(AiTransport(allowLan: true, createHttpClient: loopbackClient)),
      throwsA(
        isA<AiFailure>().having((failure) => failure.reason, 'reason', null),
      ),
    );
    body = '{"error":"unrecognized"}';
    await expectLater(
      read(transport),
      throwsA(
        isA<AiFailure>().having((failure) => failure.reason, 'reason', null),
      ),
    );
  });
}
