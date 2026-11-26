import 'dart:io';
import 'package:atlas_contribution_app/src/atlas_design.dart';
import 'package:atlas_contribution_app/src/moon/lantern_lake_scene.dart';
import 'package:atlas_contribution_app/src/moon/moon_extras_pages.dart';
import 'package:atlas_contribution_app/src/moon/wish_store.dart';
import 'package:atlas_contribution_app/src/moon/zodiac_stories.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'moon_widget_test.dart' show settle, capture, until;
import 'moon_extras_widget_test.dart' show reach;

Widget _app(Widget home) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: atlasTheme(),
  locale: const Locale('tr'),
  supportedLocales: const [Locale('tr')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: home,
);

void main() {
  setUpAll(() async {
    for (final font in {
      'Literata': 'assets/brand/Literata.ttf',
      'Plus Jakarta Sans': 'assets/brand/PlusJakartaSans.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(font.key)..addFont(rootBundle.load(font.value))).load();
    }
  });
  setUp(() => rootBundle.evict('assets/moon-zodiac-stories-v1.json'));

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'harmony last zodiac and selected tabs remain usable at $scale',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          tester.view.physicalSize = scale == 1
              ? const Size(390, 844)
              : const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final boundary = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: boundary,
              child: _app(const ZodiacHarmonyPage()),
            ),
          );
          await settle(tester);
          for (final field in ['İlk burç', 'İkinci burç']) {
            await reach(tester, find.byKey(ValueKey(field)));
            await tester.tap(find.byKey(ValueKey(field)));
            await settle(tester);
            final sign = find.byKey(const ValueKey('harmony-choice-pisces'));
            await tester.scrollUntilVisible(
              sign,
              100,
              scrollable: find
                  .descendant(
                    of: find.byType(BottomSheet),
                    matching: find.byType(Scrollable),
                  )
                  .last,
            );
            await tester.ensureVisible(sign);
            await tester.pump();
            await tester.tap(sign);
            await settle(tester);
            expect(
              find.descendant(
                of: find.byKey(ValueKey(field)),
                matching: find.text('Balık'),
              ),
              findsOneWidget,
            );
            expect(
              tester.getSemantics(find.byKey(ValueKey(field))).label,
              contains(field),
            );
            expect(tester.takeException(), isNull);
          }
          await reach(tester, find.text('Arkadaşlık'));
          await tester.tap(find.text('Arkadaşlık'));
          await settle(tester);
          await capture(tester, boundary, 'v163-harmony-before-story-$scale');
          await reach(tester, find.byType(FutureBuilder<ZodiacStories>));
          await until(tester, find.text('Balık · Balık'));
          expect(find.text('Balık · Balık'), findsOneWidget);
          await capture(tester, boundary, 'v163-harmony-$scale');
          final tryAgain = find.text('Başka bir ikili dene');
          await reach(tester, tryAgain);
          await tester.tap(tryAgain);
          await settle(tester);
          expect(
            find.descendant(
              of: find.byType(BottomSheet),
              matching: find.text('İlk burç'),
            ),
            findsOneWidget,
          );
          Navigator.of(tester.element(find.byType(BottomSheet))).pop();
          await settle(tester);
          await reach(tester, find.text('Balık · Balık'));
          expect(find.text('Balık · Balık'), findsOneWidget);
          await reach(tester, tryAgain);
          await tester.tap(tryAgain);
          await settle(tester);
          await tester.tap(find.byKey(const ValueKey('harmony-choice-aries')));
          await settle(tester);
          await reach(tester, find.text('Koç · Balık'));
          expect(find.text('Koç · Balık'), findsOneWidget);
          expect(find.textContaining('Koç resim atölyesinde'), findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      },
    );

    testWidgets(
      'lantern grows into focus and returns to lake after release at $scale',
      (tester) async {
        tester.view.physicalSize = scale == 1
            ? const Size(390, 844)
            : const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final dir = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('atlas-lantern-design-'),
        ))!;
        addTearDown(() async => dir.delete(recursive: true));
        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: _app(WishLanternPage(store: WishStore(dir))),
          ),
        );
        await settle(tester);
        final initial = tester
            .widget<LanternLakeScene>(find.byType(LanternLakeScene))
            .height;
        final lakeState = tester.state(find.byType(LanternLakeScene));
        expect(
          tester.takeException(),
          isNull,
          reason: 'Initial wish editor layout',
        );
        await tester.enterText(
          find.byType(TextField),
          'Sentetik tasarım kontrolü',
        );
        await reach(tester, find.text('Feneri göle bırak'));
        expect(
          tester.takeException(),
          isNull,
          reason: 'Wish editor after focus',
        );
        await tester.tap(find.text('Feneri göle bırak'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final earlyHeight = tester
            .widget<LanternLakeScene>(find.byType(LanternLakeScene))
            .height;
        await settle(tester);
        final scene = find.byType(LanternLakeScene);
        expect(
          tester.state(scene),
          same(lakeState),
          reason: 'The lake clock must survive the closing layout transition',
        );
        expect(
          earlyHeight,
          lessThan(tester.widget<LanternLakeScene>(scene).height),
        );
        expect(
          tester.widget<LanternLakeScene>(scene).height,
          greaterThan(initial),
        );
        final frame = tester.getSize(scene);
        expect(frame.height, lessThanOrEqualTo(360.0));
        expect(
          frame.height / frame.width,
          lessThanOrEqualTo(1.03),
          reason: 'The closing artwork stays cropped to the lake',
        );
        final scrolling = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        expect(scrolling.position.pixels, 0);
        expect(find.byType(TextField), findsNothing);
        if (scale == 1) {
          final footer = find.widgetWithText(OutlinedButton, 'Dileklerim');
          expect(
            tester.getRect(footer).bottom,
            closeTo(844 - 20, 1),
            reason:
                'The journal action uses the lower safe edge instead of leaving a large empty tail',
          );
        }
        await tester.pump(const Duration(seconds: 16));
        await capture(tester, boundary, 'v170-lantern-completed-$scale');
        await reach(tester, find.text('Dileklerim'));
        await tester.tap(find.text('Dileklerim'));
        await settle(tester);
        expect(find.text('Bu seçimde kayıtlı dileğin yok.'), findsOneWidget);
        await tester.runAsync(
          () async => expect(await dir.list().isEmpty, isTrue),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }
}
