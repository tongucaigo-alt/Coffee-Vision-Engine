import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/src/atlas_design.dart';
import 'package:atlas_contribution_app/src/atlas_home_hints.dart';
import 'package:atlas_contribution_app/src/contribution_home.dart';
import 'contribution_save_status_test.dart' show MemoryStore, PausedService;
import 'atlas_button_artwork_test.dart' show capture;
import 'home_action_finder.dart';

void main() {
  setUpAll(() async {
    for (final font in {
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
      'Plus Jakarta Sans': 'assets/brand/PlusJakartaSans.ttf',
      'Literata': 'assets/brand/Literata.ttf',
    }.entries) {
      await (FontLoader(font.key)..addFont(rootBundle.load(font.value))).load();
    }
  });
  for (final config in [
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 2.0),
    (const Size(412, 900), 2.0),
  ]) {
    testWidgets(
      'settings groups fit a finite viewport ${config.$1} / ${config.$2}',
      (t) async {
        t.view.physicalSize = config.$1;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final directory = await t.runAsync(
          () => Directory.systemTemp.createTemp('atlas-finite-settings-'),
        );
        addTearDown(() => directory!.delete(recursive: true));
        final store = MemoryStore(directory!, null)..accepted = true;
        final hints = AtlasHomeHintPreferences();
        await hints.load();
        addTearDown(hints.dispose);
        final key = GlobalKey();
        await t.pumpWidget(
          AtlasHomeHintScope(
            preferences: hints,
            child: RepaintBoundary(
              key: key,
              child: MaterialApp(
                theme: atlasTheme(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(config.$2)),
                  child: child!,
                ),
                home: ContributionHome(
                  modern: true,
                  store: store,
                  service: PausedService(store),
                  tarotPage: const SizedBox.shrink(),
                  moonPage: const SizedBox.shrink(),
                  onOpenGuide: () async {},
                  onAiSettings: () async {},
                  onReview: () async {},
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(mainDestination('Ayarlar'));
        await t.pumpAndSettle();
        expect(find.byType(Scrollable), findsNothing);
        final bar = t.getRect(find.byKey(const ValueKey('atlas-navigation')));
        for (final label in ['Görünüm', 'Araçlar', 'Destek']) {
          final tile = find.widgetWithText(ListTile, label);
          expect(tile.hitTestable(), findsOneWidget);
          expect(t.getRect(tile).bottom, lessThanOrEqualTo(bar.top));
        }
        await capture(
          t,
          key,
          'settings-root-${config.$1.width.toInt()}-${config.$2}x',
        );
        for (final label in ['Görünüm', 'Araçlar', 'Destek']) {
          await t.tap(find.widgetWithText(ListTile, label));
          await t.pumpAndSettle();
          expect(find.byType(Scrollable), findsNothing);
          for (final tile in find.byType(ListTile).evaluate()) {
            final rect = t.getRect(
              find.byElementPredicate((element) => element == tile),
            );
            expect(rect.bottom, lessThanOrEqualTo(config.$1.height));
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(config.$1.width));
          }
          expect(t.takeException(), isNull);
          await capture(
            t,
            key,
            'settings-$label-${config.$1.width.toInt()}-${config.$2}x',
          );
          await t.pageBack();
          await t.pumpAndSettle();
        }
        expect(store.draft, isNull);
        expect(store.rows, isEmpty);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
