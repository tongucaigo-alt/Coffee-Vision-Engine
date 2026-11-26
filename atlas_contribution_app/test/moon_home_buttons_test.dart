import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/src/atlas_design.dart';
import 'package:atlas_contribution_app/src/moon/horoscope.dart';
import 'package:atlas_contribution_app/src/moon/moon_home_buttons.dart';
import 'package:atlas_contribution_app/src/moon/moon_pages.dart';
import 'package:atlas_contribution_app/src/user_profile_store.dart';

const ids = ['dream', 'horoscope', 'wish', 'intuition', 'harmony'];
const labels = [
  'Rüya Günlüğü',
  'Günlük Burcum',
  'Dilek Feneri',
  'Sezgi Oyunu',
  'Burçların Tatlı Uyumu',
];
const assets = [
  '01-ruya-gunlugu.png',
  '02-gunluk-burcum.png',
  '03-dilek-feneri.png',
  '04-sezgi-oyunu.png',
  '05-burclarin-tatli-uyumu.png',
];

Future<void> loaded(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
  }
  await tester.pumpAndSettle();
}

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  final out = Platform.environment['ATLAS_MOON_HOME_CAPTURE_DIR'];
  if (out == null) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(out).create(recursive: true);
    await File('$out/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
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

  for (final config in [
    (const Size(320, 568), 1.0),
    (const Size(360, 740), 1.0),
    (const Size(384, 832), .9),
    (const Size(390, 844), 1.0),
    (const Size(320, 740), 1.6),
    (const Size(320, 568), 2.0),
  ]) {
    testWidgets('Moon home keeps full labels and safe targets at $config', (
      t,
    ) async {
      t.view.physicalSize = config.$1;
      t.view.devicePixelRatio = 1;
      t.view.padding = const FakeViewPadding(top: 40, bottom: 48);
      t.platformDispatcher.textScaleFactorTestValue = config.$2;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      late Directory temp;
      await t.runAsync(() async {
        temp = await Directory.systemTemp.createTemp('moon-home-layout-');
      });
      addTearDown(() async {
        await t.pumpWidget(const SizedBox());
        await t.runAsync(() => temp.delete(recursive: true));
      });
      final key = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: atlasTheme(),
            home: Scaffold(
              appBar: AppBar(title: const Text('Atlas')),
              bottomNavigationBar: const SafeArea(
                top: false,
                child: SizedBox(
                  height: 76,
                  child: Center(
                    child: Text(
                      'Kahve · Tarot · Ay Işığı · Kayıtlarım · Ayarlar',
                    ),
                  ),
                ),
              ),
              body: MoonHomePage(
                directory: temp,
                dream: null,
                profile: UserProfileStore(Directory('${temp.path}/profile')),
                horoscope: HoroscopeService(
                  Directory('${temp.path}/horoscope'),
                  fetch: (_) async =>
                      throw StateError('No network in layout checks'),
                ),
              ),
            ),
          ),
        ),
      );
      await loaded(t);
      expect(find.byIcon(Icons.nightlight_round), findsOneWidget);
      expect(find.text('Ay Işığı'), findsOneWidget);
      expect(find.text('Bir rüya, bir dilek, bir de sürpriz.'), findsOneWidget);
      expect(find.text('Bugün sezgilerin ne diyor?'), findsOneWidget);
      for (final greeting in [
        'Bir rüya, bir dilek, bir de sürpriz.',
        'Bugün sezgilerin ne diyor?',
      ]) {
        expect(t.widget<Text>(find.text(greeting)).textAlign, TextAlign.center);
      }
      final text = t.widget<Text>(find.text('Ay Işığı'));
      expect(text.style!.fontSize, 28);
      expect(text.style!.fontFamily, 'Literata');
      if (find.byKey(const ValueKey('moon-home-dream')).evaluate().isEmpty) {
        await t.scrollUntilVisible(
          find.byKey(const ValueKey('moon-home-dream')),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
      }
      final rects = [
        for (final id in ids) t.getRect(find.byKey(ValueKey('moon-home-$id'))),
      ];
      for (var i = 0; i < rects.length; i++) {
        expect(rects[i].left, greaterThanOrEqualTo(0));
        expect(rects[i].right, lessThanOrEqualTo(config.$1.width));
        expect(rects[i].width, greaterThanOrEqualTo(48));
        expect(rects[i].height, greaterThanOrEqualTo(48));
        final image = t.getSize(find.byKey(ValueKey('moon-art-${ids[i]}')));
        expect(image.width, greaterThanOrEqualTo(48));
        expect(image.width, closeTo(image.height, .001));
        for (var j = i + 1; j < rects.length; j++) {
          expect(
            rects[i].overlaps(rects[j]),
            false,
            reason: '${ids[i]} / ${ids[j]}',
          );
        }
      }
      final sizes = [
        for (final id in ids)
          t.getSize(find.byKey(ValueKey('moon-art-$id'))).width,
      ];
      expect(sizes[0], greaterThan(sizes[1]));
      expect(sizes[1], greaterThan(sizes[2]));
      expect(sizes[2], closeTo(sizes[3], .001));
      expect(sizes[3], closeTo(sizes[4], .001));
      if (config.$1.height >= 740 && config.$2 <= 1) {
        expect(
          find.byKey(const ValueKey('moon-cassiopeia-connections')),
          findsOneWidget,
        );
        final centers = [
          for (final id in ids)
            t.getCenter(find.byKey(ValueKey('moon-art-$id'))),
        ];
        const chain = [0, 2, 3, 4, 1];
        for (var i = 0; i < chain.length - 1; i++) {
          expect(centers[chain[i]].dx, lessThan(centers[chain[i + 1]].dx));
        }
        expect(centers[2].dy, greaterThan(centers[0].dy));
        expect(centers[2].dy, greaterThan(centers[3].dy));
        expect(centers[4].dy, greaterThan(centers[3].dy));
        expect(centers[4].dy, greaterThan(centers[1].dy));
      }
      final scroll = t
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      if (config.$2 == 1 || config.$2 == .9) {
        expect(
          scroll.maxScrollExtent,
          0,
          reason: 'normal system text stays on one page',
        );
      }
      for (final label in labels) {
        await t.ensureVisible(find.text(label));
        await t.pumpAndSettle();
        expect(find.text(label).hitTestable(), findsOneWidget);
      }
      await t.drag(find.byType(CustomScrollView), const Offset(0, 2000));
      await t.pumpAndSettle();
      await capture(
        t,
        key,
        '${config.$1.width.toInt()}-${config.$1.height.toInt()}-${config.$2}x',
      );
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'artwork and caption share one action and disabled dream stays disabled',
    (t) async {
      final called = <String>[];
      final actions = [
        for (var i = 0; i < ids.length; i++)
          MoonHomeAction(
            ids[i],
            labels[i],
            'assets/moon-home/${assets[i]}',
            i == 0 ? null : () => called.add(ids[i]),
          ),
      ];
      await t.pumpWidget(
        MaterialApp(
          theme: atlasTheme(),
          home: Scaffold(
            body: CustomScrollView(
              slivers: [MoonHomeButtons(actions: actions)],
            ),
          ),
        ),
      );
      await loaded(t);
      await t.tap(find.byKey(const ValueKey('moon-art-dream')));
      expect(called, isEmpty);
      for (var i = 1; i < ids.length; i++) {
        await t.tap(find.byKey(ValueKey('moon-art-${ids[i]}')));
        await t.pumpAndSettle();
        await t.tap(find.text(labels[i]));
        await t.pumpAndSettle();
        expect(called.where((id) => id == ids[i]).length, 2);
      }
      expect(t.takeException(), isNull);
    },
  );
}
