import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/offline_main.dart';
import 'package:atlas_contribution_app/src/atlas_design.dart';
import 'package:atlas_contribution_app/src/local_store.dart';
import 'package:atlas_contribution_app/src/moon/dream_runtime.dart';
import 'package:atlas_contribution_app/src/moon/dream_store.dart';
import 'package:atlas_contribution_app/src/moon/moon_pages.dart';
import 'package:atlas_contribution_app/src/moon/horoscope.dart';
import 'package:atlas_contribution_app/src/reading_note.dart';
import 'package:atlas_contribution_app/src/reading_speech.dart';
import 'package:atlas_contribution_app/src/note_failure.dart';
import 'package:atlas_contribution_app/src/user_profile_store.dart';
import 'coffee_guide_fixture.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> until(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 200 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  }
  expect(finder, findsWidgets);
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  final path = Platform.environment['ATLAS_MOON_CAPTURE_DIR'];
  if (path == null) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(path).create(recursive: true);
    await File('$path/$name.png').writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  late Directory temp;
  setUpAll(() async {
    for (final entry in {
      'Literata': 'assets/brand/Literata.ttf',
      'EB Garamond': 'assets/brand/EBGaramond.ttf',
      'Plus Jakarta Sans': 'assets/brand/PlusJakartaSans.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(
        entry.key,
      )..addFont(rootBundle.load(entry.value))).load();
    }
  });
  setUp(() async {
    for (final asset in [
      'assets/tarot/catalog-v1.json',
      'assets/tarot-prompt-v1.json',
      'assets/dream-prompt-v1.json',
    ]) {
      rootBundle.evict(asset);
    }
    temp = await Directory.systemTemp.createTemp('atlas-moon-ui-');
  });
  tearDown(() async {
    await temp.delete(recursive: true);
  });

  for (final size in [const Size(320, 740), const Size(390, 844)]) {
    testWidgets(
      'real startup five tabs and journal save/reopen at $size, large type',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 300)),
          );
        });
        late DraftStore source;
        await tester.runAsync(() async {
          source = DraftStore(
            Directory('${temp.path}/coffee'),
            manualRetention: true,
          );
          await source.initialize();
        });
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: OfflineStartupApp(
              store: source,
              aiEnabled: false,
              introEnabled: false,
              guideStore: DismissedGuideStore(),
            ),
          ),
        );
        await settle(tester);
        await until(tester, find.byType(NavigationBar));
        final appContext = find.byType(NavigationBar).evaluate().single;
        // Both widths use the system text scale of 1.6.
        expect(find.byType(NavigationDestination), findsNWidgets(5));
        for (final label in [
          'Tarot',
          'Ay Işığı',
          'Kayıtlarım',
          'Ayarlar',
          'Ay Işığı',
        ]) {
          await tester.tap(
            find.descendant(
              of: find.byType(NavigationBar),
              matching: find.byWidgetPredicate(
                (w) => w is NavigationDestination && w.label == label,
              ),
            ),
          );
          await settle(tester);
          expect(tester.takeException(), isNull);
        }
        expect(appContext.mounted, true);
        await capture(tester, key, 'moon-${size.width.toInt()}');
        await until(tester, find.byKey(const ValueKey('moon-home-dream')));
        await tester.runAsync(() => tester.tap(find.text('Rüya Günlüğü')));
        await settle(tester);
        await tester.tap(find.text('Rüyamı yaz'));
        await settle(tester);
        await tester.enterText(
          find.byType(TextField),
          'Sentetik rüyada mavi bir kapı gördüm.',
        );
        await tester.pump();
        await tester.ensureVisible(find.text('Rüyamı kaydet'));
        await tester.tap(find.text('Rüyamı kaydet'));
        await settle(tester);
        await until(tester, find.text('Rüyam'));
        await capture(tester, key, 'dream-saved-${size.width.toInt()}');
        expect(find.text('Rüyam'), findsOneWidget);
        expect(find.text('Rüyamı yorumla'), findsOneWidget);
        final journal = DreamStore(Directory('${temp.path}/dream-local'));
        late List<DreamEntry> rows;
        await tester.runAsync(() async {
          rows = await journal.entries();
        });
        expect(rows.length, 1);
        expect(rows.single.interpretation, null);
        await tester.tap(find.byType(BackButton));
        await settle(tester);
        await tester.tap(find.text('Sentetik rüyada mavi bir kapı gördüm.'));
        await settle(tester);
        expect(find.text('Rüyamı yorumla'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
      },
    );
  }
  testWidgets(
    'two same-day dreams, calendar selection, interpretation explicitly requested once',
    (tester) async {
      final store = DreamStore(Directory('${temp.path}/dream'));
      late DreamEntry entry;
      await tester.runAsync(() async {
        entry = await store.save('İlk sentetik rüya', DateTime(2026, 11, 13));
        await store.save('İkinci sentetik rüya', DateTime(2026, 11, 13));
      });
      var calls = 0;
      final held = Completer<String>();
      final runtime = DreamRuntime(
        store: store,
        generateReading: (_, cancel) {
          calls++;
          return held.future;
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: atlasTheme(),
          home: DreamJournalPage(runtime: runtime),
        ),
      );
      await settle(tester);
      expect(find.text('İlk sentetik rüya'), findsOneWidget);
      expect(find.text('İkinci sentetik rüya'), findsOneWidget);
      await tester.tap(find.text('Takvimden gün seç'));
      await settle(tester);
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.tap(find.text('Vazgeç'));
      await settle(tester);
      await tester.tap(find.text('İlk sentetik rüya'));
      await settle(tester);
      expect(calls, 0);
      await tester.tap(find.text('Rüyamı yorumla'));
      await settle(tester);
      expect(calls, 0);
      await tester.tap(find.widgetWithText(TextButton, 'Rüyamı yorumla'));
      await settle(tester);
      expect(calls, 1);
      await tester.tap(find.text('Yorumu iptal et'));
      await settle(tester);
      held.complete('Geç gelen sentetik yorum');
      await settle(tester);
      late DreamEntry saved;
      await tester.runAsync(() async {
        saved = (await store.get(entry.id))!;
      });
      expect(saved.state, 'cancelled');
      expect(saved.interpretation, null);
      expect(saved.text, 'İlk sentetik rüya');
      await tester.pumpWidget(const SizedBox());
      runtime.dispose();
      await settle(tester);
    },
  );
  testWidgets(
    'note prompt only at end once, full limit preserves edit, delete keeps control with store',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var seen = 0;
      var limit = true;
      var saved = '';
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: atlasTheme(),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 740),
                textScaler: TextScaler.linear(1.6),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      const SizedBox(height: 1000),
                      ReadingNote(
                        note: '',
                        promptPending: true,
                        onPromptSeen: () async {
                          seen++;
                        },
                        save: (text) async {
                          if (limit) {
                            throw const NoteStarLimit(
                              '20 fal yıldızlı. Önce bir yıldızı kaldır.',
                            );
                          }
                          saved = text;
                        },
                        manageStars: () async {
                          limit = false;
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await settle(tester);
      expect(seen, 0);
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -1000),
      );
      await settle(tester);
      expect(seen, 1);
      expect(find.text('Bu fala bir not eklemek ister misin?'), findsOneWidget);
      await tester.ensureVisible(
        find.text('Bu fala bir not eklemek ister misin?'),
      );
      await settle(tester);
      await capture(tester, key, 'umay-note-large-text');
      await tester.ensureVisible(find.text('Not ekle'));
      await tester.tap(find.text('Not ekle'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'Korunacak sentetik not');
      await tester.tap(find.text('Kaydet'));
      await settle(tester);
      expect(find.text('Korunacak sentetik not'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.ensureVisible(find.text('Yıldızları yönet'));
      await tester.tap(find.text('Yıldızları yönet'));
      await settle(tester);
      await tester.ensureVisible(find.text('Kaydet'));
      await tester.tap(find.text('Kaydet'));
      await settle(tester);
      expect(saved, 'Korunacak sentetik not');
      expect(find.byType(AlertDialog), findsNothing);
      expect(seen, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'profile only asks missing zodiac and preserves other fields, today is cached',
    (tester) async {
      final profile = UserProfileStore(Directory('${temp.path}/profile'));
      var fetches = 0;
      await tester.runAsync(
        () => profile.save(
          const UserProfile(
            addressName: 'Deneme',
            age: 30,
            maritalStatus: MaritalStatus.single,
          ),
        ),
      );
      final service = HoroscopeService(
        Directory('${temp.path}/horoscope'),
        fetch: (sign) async {
          fetches++;
          return {
            'version': 1,
            'day': horoscopeDay(DateTime.now()),
            'sign': sign.name,
            'timeZone': 'Europe/Istanbul',
            'text': 'Bugünün sentetik Türkçe yorumu.',
          };
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: atlasTheme(),
          home: DailyHoroscopePage(profile: profile, service: service),
        ),
      );
      await settle(tester);
      expect(find.text('Koç'), findsOneWidget);
      await tester.tap(find.text('Koç'));
      await settle(tester);
      expect(fetches, 1);
      expect(find.text('Bugünün sentetik Türkçe yorumu.'), findsOneWidget);
      late UserProfile saved;
      await tester.runAsync(() async {
        saved = await profile.read();
      });
      expect(saved.addressName, 'Deneme');
      expect(saved.age, 30);
      expect(saved.zodiac, ZodiacSign.aries);
      expect(saved.useZodiacInReading, false);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    },
  );
  testWidgets(
    'daily reading expires at Istanbul midnight and distinguishes a pending publication',
    (tester) async {
      final profile = UserProfileStore(Directory('${temp.path}/profile'));
      await tester.runAsync(
        () => profile.save(const UserProfile(zodiac: ZodiacSign.aries)),
      );
      var clock = DateTime.utc(2026, 11, 17, 20, 59, 55);
      var published = true;
      var connected = true;
      final service = HoroscopeService(
        Directory('${temp.path}/horoscope'),
        now: () => clock,
        fetch: (sign) async {
          if (!connected) throw const SocketException('synthetic offline');
          if (!published) throw HoroscopeUnavailable.unpublished;
          return {
            'version': 1,
            'day': horoscopeDay(clock),
            'sign': sign.name,
            'timeZone': 'Europe/Istanbul',
            'text': 'Sentetik yorum · ${horoscopeDay(clock)}',
          };
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: atlasTheme(),
          home: DailyHoroscopePage(profile: profile, service: service),
        ),
      );
      await settle(tester);
      final yesterday = find.text('Sentetik yorum · 2026-11-17');
      final waiting = find.text('Bugünün yorumu henüz hazır değil.');
      expect(yesterday, findsOneWidget);

      clock = clock.add(const Duration(seconds: 5));
      published = false;
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      expect(yesterday, findsNothing);
      expect(waiting, findsOneWidget);

      connected = false;
      await tester.tap(find.text('Yeniden dene'));
      await settle(tester);
      expect(waiting, findsNothing);
      expect(find.textContaining('Bağlantını kontrol'), findsOneWidget);

      published = connected = true;
      await tester.tap(find.text('Yeniden dene'));
      await settle(tester);
      expect(find.text('Sentetik yorum · 2026-11-18'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'speech exclusive ownership, stop on route push/disposal, no generation',
    (tester) async {
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        ReadingSpeech.channel,
        (call) async {
          calls.add(call);
          return call.method == 'speak' ? 'started' : null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          ReadingSpeech.channel,
          null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [readingRouteObserver],
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  const ReadingSpeechButton('İlk sentetik yorum'),
                  const ReadingSpeechButton('İkinci sentetik yorum'),
                  TextButton(
                    onPressed: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            const Scaffold(body: Text('Yeni ekran')),
                      ),
                    ),
                    child: const Text('Ekran değiştir'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await settle(tester);
      await tester.tap(find.text('Sesli dinle').first);
      await tester.pump();
      expect(find.text('Dinlemeyi durdur'), findsOneWidget);
      await tester.tap(find.text('Sesli dinle'));
      await tester.pump();
      expect(find.text('Dinlemeyi durdur'), findsOneWidget);
      expect(calls.where((c) => c.method == 'speak').length, 2);
      await tester.tap(find.text('Ekran değiştir'));
      await settle(tester);
      expect(calls.last.method, 'stop');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );
}
