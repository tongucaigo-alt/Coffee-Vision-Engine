import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/offline_main.dart';
import 'package:atlas_contribution_app/src/local_store.dart';
import 'coffee_guide_fixture.dart';
import 'moon_widget_test.dart' show settle, until, capture;

void main() {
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
  testWidgets('normal Moon app preserves chrome and header', (t) async {
    t.view.physicalSize = const Size(384, 832);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 40, bottom: 48);
    t.platformDispatcher.textScaleFactorTestValue = .9;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    late Directory temp;
    late DraftStore store;
    await t.runAsync(() async {
      temp = await Directory.systemTemp.createTemp('moon-app-preview-');
      store = DraftStore(
        Directory('${temp.path}/coffee'),
        manualRetention: true,
      );
      await store.initialize();
    });
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: OfflineStartupApp(
          store: store,
          aiEnabled: false,
          introEnabled: false,
          guideStore: DismissedGuideStore(),
        ),
      ),
    );
    await settle(t);
    await until(t, find.byType(NavigationBar));
    await t.tap(
      find.byWidgetPredicate(
        (w) => w is NavigationDestination && w.label == 'Ay Işığı',
      ),
    );
    await settle(t);
    await until(t, find.text('Rüya Günlüğü'));
    await capture(t, key, 'moon-app-normal');
    Map<String, double> bounds(Finder finder) {
      final r = t.getRect(finder);
      return {'x': r.left, 'y': r.top, 'w': r.width, 'h': r.height};
    }

    debugPrint(
      'MOON_CHROME ${jsonEncode({'moon': bounds(find.byIcon(Icons.nightlight_round).first), 'title': bounds(find.text('Ay Işığı').first), 'subtitle': bounds(find.text('Bir rüya, bir dilek, bir de sürpriz.')), 'navigation': bounds(find.byType(NavigationBar))})}',
    );
    expect(find.text('Bugün sezgilerin ne diyor?'), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await settle(t);
    await t.runAsync(() => temp.delete(recursive: true));
  });
}
