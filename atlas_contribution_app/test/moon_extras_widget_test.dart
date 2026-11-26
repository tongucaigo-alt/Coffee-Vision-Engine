import 'dart:io';
import 'dart:math';
import 'package:atlas_contribution_app/offline_main.dart';
import 'package:atlas_contribution_app/src/local_store.dart';
import 'coffee_guide_fixture.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/src/atlas_design.dart';
import 'package:atlas_contribution_app/src/moon/moon_extras_pages.dart';
import 'package:atlas_contribution_app/src/moon/moon_pages.dart';
import 'package:atlas_contribution_app/src/moon/wish_store.dart';
import 'package:atlas_contribution_app/src/moon/intuition_round.dart';
import 'package:atlas_contribution_app/src/moon/horoscope.dart';
import 'package:atlas_contribution_app/src/user_profile_store.dart';
import 'moon_widget_test.dart' show settle, capture;

class _NoNetwork extends HttpOverrides {
  int calls = 0;
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    calls++;
    throw StateError('Network is forbidden for these offline flows');
  }
}

class _FixedRandom implements Random {
  _FixedRandom(this.index);
  final int index;
  @override
  int nextInt(int max) => index;
  @override
  bool nextBool() => throw UnimplementedError();
  @override
  double nextDouble() => throw UnimplementedError();
}

Widget _app(Widget home) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: atlasTheme(),
  locale: const Locale('tr'),
  supportedLocales: const [Locale('tr')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: home,
);

Future<void> reach(WidgetTester tester, Finder finder) async {
  // Let the editor's scheduled caret reveal finish before scrolling to an action.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  for (
    var i = 0;
    i < 100 &&
        finder.evaluate().isEmpty &&
        find.byType(ListView).evaluate().isEmpty &&
        find.byType(SingleChildScrollView).evaluate().isEmpty;
    i++
  ) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  }
  if (finder.evaluate().isEmpty) {
    final pageScroll = find.byType(ListView).evaluate().isNotEmpty
        ? find.byType(ListView).last
        : find.byType(SingleChildScrollView).last;
    await tester.drag(pageScroll, const Offset(0, 1800));
    await settle(tester);
    for (var i = 0; i < 20 && finder.evaluate().isEmpty; i++) {
      await tester.drag(pageScroll, const Offset(0, -200));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    }
  }
  expect(finder, findsWidgets);
  await tester.ensureVisible(finder);
  await tester.pump();
}

void main() {
  late Directory temp;
  late _NoNetwork network;
  HttpOverrides? previous;
  setUpAll(() async {
    for (final entry in {
      'Literata': 'assets/brand/Literata.ttf',
      'Plus Jakarta Sans': 'assets/brand/PlusJakartaSans.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(
        entry.key,
      )..addFont(rootBundle.load(entry.value))).load();
    }
  });
  setUp(() async {
    rootBundle.evict('assets/moon-zodiac-stories-v1.json');
    temp = await Directory.systemTemp.createTemp('atlas-extras-ui-');
    network = _NoNetwork();
    previous = HttpOverrides.current;
    HttpOverrides.global = network;
  });
  tearDown(() async {
    expect(network.calls, 0);
    HttpOverrides.global = previous;
    await temp.delete(recursive: true);
  });

  testWidgets(
    'real startup connects new wish path without changing dream or coffee stores',
    (tester) async {
      late DraftStore source;
      await tester.runAsync(() async {
        source = DraftStore(
          Directory('${temp.path}/coffee'),
          manualRetention: true,
        );
        await source.initialize();
      });
      await tester.pumpWidget(
        OfflineStartupApp(
          store: source,
          aiEnabled: false,
          introEnabled: false,
          guideStore: DismissedGuideStore(),
        ),
      );
      await settle(tester);
      final moon = find.byWidgetPredicate(
        (w) => w is NavigationDestination && w.label == 'Ay Işığı',
      );
      await tester.tap(moon);
      await settle(tester);
      await reach(tester, find.text('Dilek Feneri'));
      await tester.tap(find.text('Dilek Feneri'));
      await settle(tester);
      await tester.enterText(
        find.byType(TextField),
        'Sentetik başlangıç dileği',
      );
      await reach(tester, find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await reach(tester, find.text('Feneri göle bırak'));
      await tester.tap(find.text('Feneri göle bırak'));
      await settle(tester);
      await tester.runAsync(() async {
        expect(
          (await WishStore(
            Directory('${temp.path}/wish-local'),
          ).entries()).single.text,
          'Sentetik başlangıç dileği',
        );
        expect(
          await File(
            '${temp.path}/dream-local/wish-local/wishes.json',
          ).exists(),
          false,
        );
      });
      await tester.tap(find.byType(BackButton));
      await settle(tester);
      await reach(tester, find.text('Rüya Günlüğü'));
      await tester.tap(find.text('Rüya Günlüğü'));
      await settle(tester);
      expect(find.text('Rüyamı yaz'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    },
  );

  testWidgets(
    'wish save failure keeps editor text, unchecked retry can still release',
    (tester) async {
      final blockingFile = File('${temp.path}/blocked');
      await tester.runAsync(() => blockingFile.writeAsString('block'));
      await tester.pumpWidget(
        _app(
          WishLanternPage(
            store: WishStore(Directory('${blockingFile.path}/wishes')),
          ),
        ),
      );
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'Sentetik hata denemesi');
      await reach(tester, find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await reach(tester, find.text('Feneri göle bırak'));
      await tester.tap(find.text('Feneri göle bırak'));
      await settle(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Sentetik hata denemesi',
      );
      expect(find.text('Bir dilek, küçük bir ışık…'), findsNothing);
      await reach(tester, find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await reach(tester, find.text('Feneri göle bırak'));
      await tester.tap(find.text('Feneri göle bırak'));
      await settle(tester);
      expect(find.text('Bir dilek, küçük bir ışık…'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  for (final save in [false, true]) {
    testWidgets(
      'wish checkbox defaults off, save=$save, double tap, restart and delete',
      (tester) async {
        final store = WishStore(Directory('${temp.path}/wish-local'));
        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: _app(WishLanternPage(store: store)),
          ),
        );
        await settle(tester);
        expect(
          tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          false,
        );
        await tester.enterText(
          find.byType(TextField),
          'Sentetik dilek, özel veri içermez.',
        );
        if (save) await tester.tap(find.byType(CheckboxListTile));
        await reach(tester, find.text('Feneri göle bırak'));
        await tester.pump();
        final releasePoint = tester.getCenter(find.text('Feneri göle bırak'));
        await tester.tapAt(releasePoint);
        await tester.tapAt(releasePoint);
        await settle(tester);
        expect(find.text('Bir dilek, küçük bir ışık…'), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(find.byType(CheckboxListTile), findsNothing);
        await capture(tester, boundary, 'extras-lantern-moving-$save');
        await tester.pump(const Duration(seconds: 13));
        await capture(tester, boundary, 'extras-lantern-far-$save');
        expect(find.text('Bir dilek, küçük bir ışık…'), findsOneWidget);
        late List<WishEntry> rows;
        await tester.runAsync(
          () async => rows = await WishStore(store.directory).entries(),
        );
        expect(rows.length, save ? 1 : 0);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(
          _app(WishLanternPage(store: WishStore(store.directory))),
        );
        await settle(tester);
        expect(
          tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          false,
        );
        await reach(tester, find.text('Dileklerim'));
        await tester.tap(find.text('Dileklerim'));
        await settle(tester);
        if (save) {
          await tester.tap(find.text('Sentetik dilek, özel veri içermez.'));
          await settle(tester);
          expect(find.byType(SelectableText), findsOneWidget);
          await tester.tap(find.text('Dileği sil'));
          await settle(tester);
          await tester.tap(find.text('Vazgeç'));
          await settle(tester);
          await tester.tap(find.text('Dileği sil'));
          await settle(tester);
          await tester.tap(find.text('Sil'));
          await settle(tester);
          expect(find.text('Bu seçimde kayıtlı dileğin yok.'), findsOneWidget);
          await tester.runAsync(
            () async =>
                expect(await WishStore(store.directory).entries(), isEmpty),
          );
        } else {
          expect(find.text('Bu seçimde kayıtlı dileğin yok.'), findsOneWidget);
          await tester.runAsync(
            () async => expect(await store.directory.exists(), false),
          );
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }
  testWidgets(
    'calendar filters multiple same-day wishes without losing other days',
    (tester) async {
      final store = WishStore(temp);
      await tester.runAsync(() async {
        await store.save('Önceki gün', DateTime(2026, 11, 15), id: 'a');
        await store.save('Bugün bir', DateTime(2026, 11, 16, 10), id: 'b');
        await store.save('Bugün iki', DateTime(2026, 11, 16, 12), id: 'c');
      });
      await tester.pumpWidget(_app(WishJournalPage(store: store)));
      await settle(tester);
      await tester.tap(find.text('Takvimden gün seç'));
      await settle(tester);
      final dialog = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      // Exercise the actual date picker callback with a deterministic historic date.
      expect(dialog.helpText, 'Dileklerini görmek istediğin günü seç');
      Navigator.of(
        tester.element(find.byType(DatePickerDialog)),
      ).pop(DateTime(2026, 11, 16));
      await settle(tester);
      expect(find.text('Bugün bir'), findsOneWidget);
      expect(find.text('Bugün iki'), findsOneWidget);
      expect(find.text('Önceki gün'), findsNothing);
      await tester.tap(find.text('Tüm günler'));
      await settle(tester);
      expect(find.text('Önceki gün'), findsOneWidget);
    },
  );

  for (final chosen in [0, 2]) {
    testWidgets(
      'stone $chosen locks first touch, correct reveal persists; replay resets',
      (tester) async {
        var rounds = 0;
        final history = <IntuitionRound>[];
        await tester.pumpWidget(
          _app(
            IntuitionGamePage(
              newRound: () {
                rounds++;
                final round = IntuitionRound(
                  random: _FixedRandom(rounds == 1 ? 2 : 1),
                );
                history.add(round);
                return round;
              },
            ),
          ),
        );
        await settle(tester);
        expect(rounds, 1);
        await tester.tap(find.byKey(ValueKey('moon-stone-$chosen')));
        await tester.tap(
          find.byKey(ValueKey('moon-stone-${(chosen + 1) % 3}')),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 10));
        expect(history.single.selected, chosen);
        expect(history.single.star, 2);
        expect(
          find.text(
            chosen == 2 ? 'Bu tur yıldızı buldun.' : 'Yıldız bu kez buradaydı.',
          ),
          findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 25));
        expect(find.text('Yeniden oyna'), findsOneWidget);
        await reach(tester, find.text('Yeniden oyna'));
        await tester.tap(find.text('Yeniden oyna'));
        await tester.pump();
        expect(rounds, 2);
        expect(history.last.selected, null);
        expect(history.last.star, 1);
        expect(find.text('Yeniden oyna'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('moon-stone-1')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 10));
        expect(find.text('Bu tur yıldızı buldun.'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }

  Future<void> pick(WidgetTester tester, String field, String sign) async {
    await reach(tester, find.byKey(ValueKey(field)));
    await tester.tap(find.byKey(ValueKey(field)));
    await settle(tester);
    if (find.text(sign).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text(sign),
        100,
        scrollable: find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Scrollable),
            )
            .last,
      );
    }
    await tester.ensureVisible(find.text(sign).last);
    await tester.pump();
    await tester.tap(find.text(sign).last);
    await settle(tester);
  }

  testWidgets(
    'harmony tabs preserve selections, reverse and self pairs work completely offline',
    (tester) async {
      await tester.pumpWidget(_app(const ZodiacHarmonyPage()));
      await settle(tester);
      await pick(tester, 'İlk burç', 'Boğa');
      await pick(tester, 'İkinci burç', 'İkizler');
      await settle(tester);
      expect(
        find.textContaining('geçen hafta söz ettiği tatlıyı'),
        findsOneWidget,
      );
      await tester.tap(find.text('Arkadaşlık'));
      await settle(tester);
      expect(find.textContaining('Bir kahve için buluşurlar'), findsOneWidget);
      expect(find.text('Boğa'), findsOneWidget);
      expect(find.text('İkizler'), findsOneWidget);
      await pick(tester, 'İlk burç', 'İkizler');
      await pick(tester, 'İkinci burç', 'Boğa');
      expect(find.textContaining('Bir kahve için buluşurlar'), findsOneWidget);
      await tester.tap(find.text('İlişki'));
      await settle(tester);
      expect(
        find.textContaining('geçen hafta söz ettiği tatlıyı'),
        findsOneWidget,
      );
      await pick(tester, 'İlk burç', 'Boğa');
      expect(find.text('Boğa · Boğa'), findsOneWidget);
      expect(find.textContaining('aynı son zeytine'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'all five entries, new routes and screenshots on narrow screen scale=$scale',
      (tester) async {
        tester.view.physicalSize = scale == 1
            ? const Size(390, 844)
            : const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final boundary = GlobalKey();
        final home = MoonHomePage(
          directory: temp,
          dream: null,
          profile: UserProfileStore(Directory('${temp.path}/profile')),
          horoscope: HoroscopeService(
            Directory('${temp.path}/horoscope'),
            fetch: (_) async =>
                throw StateError('Daily service must stay independent'),
          ),
        );
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: _app(Scaffold(body: home)),
          ),
        );
        await settle(tester);
        await capture(tester, boundary, 'extras-home-$scale');
        for (final entry in [
          'Rüya Günlüğü',
          'Günlük Burcum',
          'Dilek Feneri',
          'Sezgi Oyunu',
          'Burçların Tatlı Uyumu',
        ]) {
          await reach(tester, find.text(entry));
          await settle(tester);
          expect(tester.takeException(), isNull);
        }
        for (final entry in [
          'Dilek Feneri',
          'Sezgi Oyunu',
          'Burçların Tatlı Uyumu',
        ]) {
          await reach(tester, find.text(entry));
          await tester.tap(find.text(entry));
          await settle(tester);
          await capture(
            tester,
            boundary,
            'extras-${entry == 'Dilek Feneri'
                ? 'wish'
                : entry == 'Sezgi Oyunu'
                ? 'game'
                : 'harmony'}-$scale',
          );
          if (entry == 'Dilek Feneri') {
            await tester.enterText(find.byType(TextField), 'Sentetik dilek');
            await tester.pump();
            // Simulate an open keyboard and confirm the action remains reachable by scrolling.
            tester.view.viewInsets = const FakeViewPadding(bottom: 220);
            await tester.pump();
            await reach(tester, find.text('Feneri göle bırak'));
            await settle(tester);
            await capture(tester, boundary, 'extras-wish-keyboard-$scale');
            tester.view.resetViewInsets();
          } else if (entry == 'Sezgi Oyunu') {
            await reach(tester, find.byKey(const ValueKey('moon-stone-0')));
            await tester.tap(find.byKey(const ValueKey('moon-stone-0')));
            await tester.pump();
            await tester.pump(const Duration(seconds: 10));
            await capture(tester, boundary, 'extras-game-result-$scale');
          } else {
            await pick(tester, 'İlk burç', 'Koç');
            await pick(tester, 'İkinci burç', 'Yengeç');
            await reach(tester, find.byType(Card));
            await settle(tester);
            await capture(tester, boundary, 'extras-harmony-result-$scale');
          }
          expect(tester.takeException(), isNull);
          await tester.tap(find.byType(BackButton));
          await settle(tester);
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }
}
