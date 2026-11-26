import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/src/atlas_design.dart';
import 'package:atlas_contribution_app/src/moon/dream_runtime.dart';
import 'package:atlas_contribution_app/src/moon/dream_store.dart';
import 'package:atlas_contribution_app/src/moon/horoscope.dart';
import 'package:atlas_contribution_app/src/moon/horoscope_display.dart';
import 'package:atlas_contribution_app/src/moon/moon_date_format.dart';
import 'package:atlas_contribution_app/src/moon/moon_pages.dart';
import 'package:atlas_contribution_app/src/user_profile_store.dart';
import 'package:atlas_contribution_app/src/reading_speech.dart';

import 'moon_widget_test.dart' show capture, settle;

final _today = DateTime.utc(2026, 11, 17, 9);

class _PendingDreamStore extends DreamStore {
  _PendingDreamStore(super.directory, this.pending);
  final Future<List<DreamEntry>> pending;
  @override
  Future<List<DreamEntry>> entries() => pending;
}

void main() {
  late Directory temp;

  setUpAll(() async {
    for (final font in {
      'Literata': 'assets/brand/Literata.ttf',
      'Plus Jakarta Sans': 'assets/brand/PlusJakartaSans.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(font.key)..addFont(rootBundle.load(font.value))).load();
    }
  });

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('atlas-moon-design-');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  test(
    'Turkish display dates retain valid calendar days and ISO storage keys',
    () {
      const months = [
        'Ocak',
        'Şubat',
        'Mart',
        'Nisan',
        'Mayıs',
        'Haziran',
        'Temmuz',
        'Ağustos',
        'Eylül',
        'Ekim',
        'Kasım',
        'Aralık',
      ];
      for (var month = 1; month <= 12; month++) {
        expect(
          moonLongDate(DateTime(2026, month, 17)),
          '17 ${months[month - 1]} 2026',
        );
      }
      expect(moonShortDate(DateTime(2026, 1, 7)), '07.01.2026');
      expect(moonLongDay('2024-02-29'), '29 Şubat 2024');
      expect(moonShortDay('2026-11-17'), '17.11.2026');
      expect(moonDateFromDay('2026-02-29'), isNull);
      expect(moonDateFromDay('2026-13-17'), isNull);
      expect(moonLongDay('unavailable'), 'unavailable');
      expect(moonDateFromDay('2026-11-17')!.hour, 0);
      expect(dreamDay(_today), '2026-11-17');
    },
  );

  test(
    'daily display only removes an exact first header and paired bold markers',
    () {
      const rawBody =
          'Bugün **sakin** ilerle, acele etme.\n\n“İyi misin?” diye sor. Son **açık';
      const cleanBody =
          'Bugün sakin ilerle, acele etme.\n\n“İyi misin?” diye sor. Son **açık';
      for (final header in [
        '2026-11-17 · Koç',
        'Koç | 17.11.2026',
        '**17 Kasım 2026 – Koç**',
        '\n  **17 KASIM 2026 — KOÇ**  ',
      ]) {
        expect(
          horoscopeDisplayText(
            '$header\r\n\r\n$rawBody',
            day: '2026-11-17',
            sign: 'Koç',
          ),
          cleanBody,
        );
      }
      for (final header in [
        '18 Kasım 2026 — Koç',
        '17 Kasım 2026 — Boğa',
        '17 Kasım 2026 — Koç için günlük yorum',
        'Bugüne küçük bir bakış',
      ]) {
        expect(
          horoscopeDisplayText(
            '$header\n$rawBody',
            day: '2026-11-17',
            sign: 'Koç',
          ),
          '$header\n$cleanBody',
        );
      }
      const later = 'Giriş.\n17 Kasım 2026 — Koç\nGövde.';
      expect(
        horoscopeDisplayText(later, day: '2026-11-17', sign: 'Koç'),
        later,
      );
      expect(
        horoscopeDisplayText(
          '**17 Kasım 2026 — Koç**',
          day: '2026-11-17',
          sign: 'Koç',
        ),
        isEmpty,
      );
      expect(horoscopeDisplayText('', day: '2026-11-17', sign: 'Koç'), isEmpty);
      expect(
        horoscopeDisplayText('**Metin.**', day: 'invalid', sign: 'Koç'),
        'Metin.',
      );
    },
  );

  test(
    'daily opening keeps the complete body and only emphasizes a short finished sentence',
    () {
      const body = 'Bugün küçük bir mola iyi gelebilir. Devamı değişmez.';
      final end = horoscopeOpeningLength(body);
      expect(body.substring(0, end), 'Bugün küçük bir mola iyi gelebilir.');
      expect(body.substring(end), ' Devamı değişmez.');
      const quote = '“Bir nefes al.” Sonra devam et.';
      expect(
        quote.substring(0, horoscopeOpeningLength(quote)),
        '“Bir nefes al.”',
      );
      const decimal = '3.5 saat yerine kısa bir mola düşün. Devam.';
      expect(
        decimal.substring(0, horoscopeOpeningLength(decimal)),
        '3.5 saat yerine kısa bir mola düşün.',
      );
      const abbreviation = 'Dr. Deniz ile konuşmak iyi gelebilir. Devam.';
      expect(
        abbreviation.substring(0, horoscopeOpeningLength(abbreviation)),
        'Dr. Deniz ile konuşmak iyi gelebilir.',
      );
      expect(horoscopeOpeningLength('Noktalaması olmayan eski bir metin'), 0);
      expect(
        horoscopeOpeningLength('${List.filled(81, 'a').join(' ')}. Son.'),
        0,
      );
      expect(horoscopeOpeningLength(''), 0);
    },
  );

  for (final scenario in [
    (name: 'normal', size: const Size(390, 844), scale: 1.0),
    (name: 'narrow-large', size: const Size(320, 568), scale: 2.0),
  ]) {
    testWidgets(
      'journal, editor and zodiac remain usable at ${scenario.name}',
      (tester) async {
        tester.view.physicalSize = scenario.size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scenario.scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(() => tester.pumpWidget(const SizedBox()));

        final store = DreamStore(
          Directory('${temp.path}/dreams'),
          now: () => _today,
        );
        final runtime = DreamRuntime(
          store: store,
          generateReading: (_, _) async =>
              throw StateError('No AI in design tests'),
        );
        addTearDown(runtime.dispose);
        var boundary = GlobalKey();
        Future<void> show(Widget page) async {
          boundary = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: boundary,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: atlasTheme(),
                home: page,
              ),
            ),
          );
          await settle(tester);
        }

        await show(DreamJournalPage(runtime: runtime));
        expect(find.byKey(const ValueKey('dream-filter-date')), findsNothing);
        expect(find.byKey(const ValueKey('dream-filter-stars')), findsNothing);
        expect(tester.takeException(), isNull);
        await capture(tester, boundary, 'journal-${scenario.name}');
        await tester.scrollUntilVisible(
          find.text(
            'Bir görüntü, bir his ya da tek bir cümleyle başlayabilirsin.',
          ),
          180,
        );
        await tester.pump();
        expect(find.byIcon(Icons.auto_stories_outlined), findsOneWidget);
        expect(find.text('İlk rüyanı buraya bırak.'), findsOneWidget);
        expect(find.text('Rüyamı yaz'), findsOneWidget);
        expect(
          find.text('Yorum yalnız sen istediğinde hazırlanır.'),
          findsOneWidget,
        );
        await capture(tester, boundary, 'journal-empty-${scenario.name}');
        expect(tester.takeException(), isNull);

        await show(DreamWritePage(store: store));
        expect(find.text('17 Kasım 2026'), findsOneWidget);
        expect(find.text('Rüyan bu telefona kaydedilir.'), findsOneWidget);
        expect(find.text('0/12000'), findsNothing);
        final emptyFieldHeight = tester.getSize(find.byType(TextField)).height;
        final save = find.widgetWithText(FilledButton, 'Rüyamı kaydet');
        await capture(tester, boundary, 'dream-write-${scenario.name}');
        await tester.dragFrom(const Offset(10, 280), const Offset(0, -1200));
        await tester.pump();
        await tester.ensureVisible(save);
        await tester.pump();
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        final caption = find.text('Rüyamı kaydet');
        final ink = DefaultTextStyle.of(tester.element(caption)).style.color!;
        final contrast =
            (atlasCream.computeLuminance() + .05) /
            (ink.computeLuminance() + .05);
        expect(contrast, greaterThanOrEqualTo(4.5));
        expect(tester.takeException(), isNull);
        await capture(tester, boundary, 'dream-save-${scenario.name}');
        await tester.enterText(
          find.byType(TextField),
          List.filled(8, 'Rüyamda deniz gördüm.').join('\n'),
        );
        await tester.pump();
        expect(
          tester.getSize(find.byType(TextField)).height,
          greaterThan(emptyFieldHeight),
        );
        await tester.dragFrom(const Offset(10, 280), const Offset(0, -1200));
        await tester.pump();
        await tester.ensureVisible(save);
        await tester.pump();
        expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
        expect(tester.takeException(), isNull);

        final profile = UserProfileStore(Directory('${temp.path}/profile'));
        await tester.runAsync(
          () => profile.save(
            const UserProfile(
              addressName: 'Deneme',
              age: 30,
              maritalStatus: MaritalStatus.single,
            ),
          ),
        );
        final fetched = <ZodiacSign>[];
        final service = HoroscopeService(
          Directory('${temp.path}/horoscope'),
          now: () => _today,
          fetch: (sign) async {
            fetched.add(sign);
            return {
              'version': 1,
              'day': '2026-11-17',
              'sign': sign.name,
              'timeZone': 'Europe/Istanbul',
              'text': 'Bugünün sentetik Türkçe yorumu.',
            };
          },
        );
        await show(DailyHoroscopePage(profile: profile, service: service));
        expect(find.text('17 Kasım 2026'), findsOneWidget);
        final first = find.byKey(const ValueKey('daily-sign-aries'));
        final second = find.byKey(const ValueKey('daily-sign-taurus'));
        final firstRect = tester.getRect(first);
        final secondRect = tester.getRect(second);
        if (scenario.scale == 1) {
          expect(secondRect.top, closeTo(firstRect.top, .1));
          expect(secondRect.left, greaterThan(firstRect.right));
        } else {
          expect(secondRect.top, greaterThanOrEqualTo(firstRect.bottom));
          expect(secondRect.left, closeTo(firstRect.left, .1));
        }
        for (final sign in ZodiacSign.values) {
          expect(
            tester
                .getSize(find.byKey(ValueKey('daily-sign-${sign.name}')))
                .height,
            greaterThanOrEqualTo(48),
          );
        }
        expect(tester.takeException(), isNull);
        await capture(tester, boundary, 'daily-signs-${scenario.name}');
        // The last sign remains reachable in the large-text scrolling layout.
        final last = find.byKey(const ValueKey('daily-sign-pisces'));
        await tester.ensureVisible(last);
        await tester.pump();
        await tester.tap(last);
        await settle(tester);
        expect(fetched, [ZodiacSign.pisces]);
        expect(find.text('Bugünün sentetik Türkçe yorumu.'), findsOneWidget);
        late UserProfile saved;
        await tester.runAsync(() async => saved = await profile.read());
        expect(saved.zodiac, ZodiacSign.pisces);
        expect(saved.addressName, 'Deneme');
        expect(saved.age, 30);
        expect(saved.maritalStatus, MaritalStatus.single);
        expect(saved.useZodiacInReading, false);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
      },
    );
  }

  testWidgets(
    'pending or failed journals never claim a first-use empty state',
    (tester) async {
      final pending = Completer<List<DreamEntry>>();
      final store = _PendingDreamStore(
        Directory('${temp.path}/pending'),
        pending.future,
      );
      final runtime = DreamRuntime(
        store: store,
        generateReading: (_, _) async => throw StateError('No AI'),
      );
      addTearDown(runtime.dispose);
      addTearDown(() => tester.pumpWidget(const SizedBox()));
      await tester.pumpWidget(
        MaterialApp(
          theme: atlasTheme(),
          home: DreamJournalPage(runtime: runtime),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('İlk rüyanı buraya bırak.'), findsNothing);
      expect(find.byKey(const ValueKey('dream-filter-date')), findsNothing);
      pending.completeError(const FileSystemException('synthetic'));
      await tester.pump();
      expect(find.textContaining('Rüya günlüğü okunamadı'), findsOneWidget);
      expect(find.text('İlk rüyanı buraya bırak.'), findsNothing);
      expect(find.byKey(const ValueKey('dream-filter-stars')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final scenario in [
    (name: 'normal', size: const Size(390, 844), scale: 1.0),
    (name: 'narrow-large', size: const Size(320, 568), scale: 2.0),
  ]) {
    testWidgets(
      'daily display and speech share the whole cleaned cached text at ${scenario.name}',
      (tester) async {
        tester.view.physicalSize = scenario.size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scenario.scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(() => tester.pumpWidget(const SizedBox()));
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
        const raw =
            '**17 Kasım 2026 — Koç**\n\n**Bugün küçük bir mola iyi gelebilir.** İkinci cümlenin, virgülü; korunur!\n\nSon paragraf olduğu gibi kalır.';
        const body =
            'Bugün küçük bir mola iyi gelebilir. İkinci cümlenin, virgülü; korunur!\n\nSon paragraf olduğu gibi kalır.';
        final profile = UserProfileStore(Directory('${temp.path}/profile'));
        var fetches = 0;
        final service = HoroscopeService(
          Directory('${temp.path}/horoscope'),
          now: () => _today,
          fetch: (sign) async {
            fetches++;
            return {
              'version': 1,
              'day': '2026-11-17',
              'sign': sign.name,
              'timeZone': 'Europe/Istanbul',
              'text': raw,
            };
          },
        );
        late List<int> cacheBefore;
        final cache = File('${service.directory.path}/aries.json');
        await tester.runAsync(() async {
          await profile.save(const UserProfile(zodiac: ZodiacSign.aries));
          await service.today(ZodiacSign.aries);
          cacheBefore = await cache.readAsBytes();
        });
        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: atlasTheme(),
              navigatorObservers: [readingRouteObserver],
              home: DailyHoroscopePage(profile: profile, service: service),
            ),
          ),
        );
        await settle(tester);
        expect(fetches, 1);
        expect(find.text('Koç'), findsOneWidget);
        expect(find.text('17 Kasım 2026'), findsOneWidget);
        final rendered = tester.widget<SelectableText>(
          find.byKey(const ValueKey('daily-reading-body')),
        );
        expect(rendered.textSpan!.toPlainText(), body);
        final opening = rendered.textSpan!.children!.first as TextSpan;
        expect(opening.text, 'Bugün küçük bir mola iyi gelebilir.');
        expect(opening.style!.fontWeight, FontWeight.w600);
        expect(
          tester
              .widget<ReadingSpeechButton>(find.byType(ReadingSpeechButton))
              .text,
          body,
        );
        final headerRect = tester.getRect(
          find.byKey(const ValueKey('daily-reading-header')),
        );
        final listenRect = tester.getRect(find.byType(ReadingSpeechButton));
        final bodyRect = tester.getRect(
          find.byKey(const ValueKey('daily-reading-body')),
        );
        expect(listenRect.top, greaterThanOrEqualTo(headerRect.bottom));
        expect(listenRect.bottom, lessThanOrEqualTo(bodyRect.top));
        await capture(tester, boundary, 'daily-reading-${scenario.name}');
        await tester.tap(find.text('Sesli dinle'));
        await tester.pump();
        expect(
          (calls.singleWhere((c) => c.method == 'speak').arguments
              as Map)['text'],
          body,
        );
        await tester.scrollUntilVisible(
          find.text('Burç yorumları eğlence ve öz değerlendirme içindir.'),
          220,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pump();
        expect(
          find.text('Bugünün telefona kaydedilen yorumu.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.runAsync(() async {
          expect(await cache.readAsBytes(), cacheBefore);
          expect((await service.cached(ZodiacSign.aries))!.text, raw);
        });
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        expect(calls.last.method, 'stop');
        expect(fetches, 1);
      },
    );
  }

  testWidgets(
    'header-only daily text has no listen action and legacy body remains selectable',
    (tester) async {
      final profile = UserProfileStore(Directory('${temp.path}/profile'));
      await tester.runAsync(
        () => profile.save(const UserProfile(zodiac: ZodiacSign.aries)),
      );
      for (final raw in [
        '**17 Kasım 2026 — Koç**',
        'Noktalaması olmayan eski bir yorum',
      ]) {
        final service = HoroscopeService(
          Directory('${temp.path}/${raw.length}'),
          now: () => _today,
          fetch: (sign) async => {
            'version': 1,
            'day': '2026-11-17',
            'sign': sign.name,
            'timeZone': 'Europe/Istanbul',
            'text': raw,
          },
        );
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: atlasTheme(),
            home: DailyHoroscopePage(profile: profile, service: service),
          ),
        );
        await settle(tester);
        expect(find.text('17 Kasım 2026'), findsOneWidget);
        expect(find.text('Koç'), findsOneWidget);
        if (raw.startsWith('**')) {
          expect(
            find.text('Bu yorumda görüntülenecek metin yok.'),
            findsOneWidget,
          );
          expect(find.byType(ReadingSpeechButton), findsNothing);
          expect(
            find.byKey(const ValueKey('daily-reading-body')),
            findsNothing,
          );
        } else {
          final rendered = tester.widget<SelectableText>(
            find.byKey(const ValueKey('daily-reading-body')),
          );
          expect(rendered.textSpan!.toPlainText(), raw);
          expect(
            (rendered.textSpan!.children!.single as TextSpan).style,
            isNull,
          );
          expect(find.byType(ReadingSpeechButton), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'empty star results retain the filters and editor character limit stays accessible',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final store = DreamStore(
        Directory('${temp.path}/dreams'),
        now: () => _today,
      );
      await tester.runAsync(() => store.save('Tek rüyam', _today));
      final runtime = DreamRuntime(
        store: store,
        generateReading: (_, _) async => throw StateError('No AI'),
      );
      addTearDown(runtime.dispose);
      addTearDown(() => tester.pumpWidget(const SizedBox()));
      await tester.pumpWidget(
        MaterialApp(
          theme: atlasTheme(),
          home: DreamJournalPage(runtime: runtime),
        ),
      );
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('dream-filter-stars')));
      await tester.pump();
      expect(find.text('Bu seçimde kayıtlı rüyan yok.'), findsOneWidget);
      expect(find.text('İlk rüyanı buraya bırak.'), findsNothing);
      expect(find.byKey(const ValueKey('dream-filter-date')), findsOneWidget);
      expect(find.byKey(const ValueKey('dream-filter-stars')), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: atlasTheme(),
          home: DreamWritePage(store: store),
        ),
      );
      await tester.pump();
      final field = find.byType(TextField);
      expect(
        tester.getSemantics(field).getSemanticsData().maxValueLength,
        12000,
      );
      await tester.enterText(field, List.filled(10999, 'a').join());
      await tester.pump();
      expect(find.text('10999/12000'), findsNothing);
      expect(
        tester.getSemantics(field).getSemanticsData().maxValueLength,
        12000,
      );
      await tester.enterText(field, List.filled(11000, 'a').join());
      await tester.pump();
      expect(find.text('11000/12000'), findsOneWidget);
      await tester.enterText(field, List.filled(12001, 'a').join());
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .controller
            .text
            .length,
        12000,
      );
      expect(find.text('12000/12000'), findsOneWidget);
      expect(
        tester.getSemantics(field).getSemanticsData().maxValueLength,
        12000,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    },
  );

  testWidgets(
    'journal dates are compact and the star filter keeps its behavior',
    (tester) async {
      final store = DreamStore(
        Directory('${temp.path}/dreams'),
        now: () => _today,
      );
      await tester.runAsync(() async {
        final entry = await store.save('Yıldızlı rüyam', _today);
        await store.begin(entry.id, 'synthetic');
        await store.finish(
          entry.id,
          'synthetic',
          'completed',
          text: 'Sentetik yorum.',
        );
        await store.setStarred(entry.id, true);
        await store.save('Diğer rüyam', DateTime(2026, 11, 16));
      });
      final runtime = DreamRuntime(
        store: store,
        generateReading: (_, _) async =>
            throw StateError('No AI in design tests'),
      );
      addTearDown(runtime.dispose);
      addTearDown(() => tester.pumpWidget(const SizedBox()));
      await tester.pumpWidget(
        MaterialApp(
          theme: atlasTheme(),
          home: DreamJournalPage(runtime: runtime),
        ),
      );
      await settle(tester);
      expect(find.text('17.11.2026 · Yorum kayıtlı'), findsOneWidget);
      expect(find.text('16.11.2026 · Rüya kaydedildi'), findsOneWidget);
      final filter = find.byKey(const ValueKey('dream-filter-stars'));
      for (final key in ['dream-filter-date', 'dream-filter-stars']) {
        final button = find.byKey(ValueKey(key));
        expect(tester.widget(button), isA<OutlinedButton>());
        expect(tester.getSize(button).height, greaterThanOrEqualTo(52));
      }
      await tester.tap(filter);
      await tester.pump();
      expect(find.text('Yıldızlı rüyam'), findsOneWidget);
      expect(find.text('Diğer rüyam'), findsNothing);
      await tester.tap(filter);
      await tester.pump();
      expect(find.text('Diğer rüyam'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
