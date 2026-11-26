import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/src/atlas_design.dart';
import 'package:atlas_contribution_app/src/moon/intuition_round.dart';
import 'package:atlas_contribution_app/src/moon/moon_intuition_page.dart';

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

const _intro = 'Üç taştan birinde yıldız var. İçinden gelen taşı seç.';

Widget _app({
  IntuitionRound Function()? newRound,
  GlobalKey? boundary,
  bool disableAnimations = false,
}) => RepaintBoundary(
  key: boundary,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: atlasTheme(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(disableAnimations: disableAnimations),
      child: child!,
    ),
    home: IntuitionGamePage(newRound: newRound),
  ),
);

Future<Uint8List> _stonePixels(WidgetTester tester, int index) async {
  late Uint8List pixels;
  await tester.runAsync(() async {
    final painter = tester
        .widget<CustomPaint>(find.byKey(ValueKey('moon-stone-art-$index')))
        .painter!;
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), const Size(100, 114));
    final picture = recorder.endRecording();
    final image = await picture.toImage(100, 114);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    pixels = Uint8List.fromList(data!.buffer.asUint8List());
    image.dispose();
    picture.dispose();
  });
  return pixels;
}

Future<void> _capture(
  WidgetTester tester,
  GlobalKey boundary,
  String name,
) async {
  final directory = Platform.environment['ATLAS_MOON_INTUITION_CAPTURE_DIR'];
  if (directory == null) return;
  await tester.runAsync(() async {
    final render =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await render.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(directory).create(recursive: true);
    await File('$directory/$name.png').writeAsBytes(data!.buffer.asUint8List());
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

  testWidgets(
    'selection locks immediately and keeps the star hidden until three seconds',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final round = IntuitionRound(random: _FixedRandom(2));
        await tester.pumpWidget(_app(newRound: () => round));
        await tester.pump();
        expect(find.text(_intro), findsOneWidget);
        expect(find.byType(Card), findsNothing);
        expect(find.byType(AtlasPrimaryButton), findsNothing);
        final initialPixels = [
          for (var i = 0; i < 3; i++) await _stonePixels(tester, i),
        ];
        expect(initialPixels[1], orderedEquals(initialPixels[0]));
        expect(initialPixels[2], orderedEquals(initialPixels[0]));
        for (var i = 1; i <= 3; i++) {
          final node = tester.getSemantics(find.bySemanticsLabel('Ay taşı $i'));
          expect(
            node.getSemanticsData().hasAction(ui.SemanticsAction.tap),
            true,
          );
        }
        final first = tester.getSemantics(find.bySemanticsLabel('Ay taşı 1'));
        first.owner!.performAction(first.id, ui.SemanticsAction.tap);
        await tester.pump();
        expect(round.selected, 0);
        expect(find.text('Yıldız beliriyor…'), findsOneWidget);
        expect(
          await _stonePixels(tester, 0),
          isNot(orderedEquals(initialPixels[0])),
          reason: 'The chosen stone must acknowledge selection immediately.',
        );
        for (var i = 1; i <= 3; i++) {
          final data = tester
              .getSemantics(find.bySemanticsLabel('Ay taşı $i'))
              .getSemanticsData();
          expect(data.hasAction(ui.SemanticsAction.tap), false);
          expect(data.flagsCollection.isSelected == ui.Tristate.isTrue, i == 1);
        }
        await tester.tap(find.byKey(const ValueKey('moon-stone-2')));
        expect(round.selected, 0);
        await tester.pump(const Duration(milliseconds: 2999));
        expect(await _stonePixels(tester, 2), orderedEquals(initialPixels[2]));
        expect(find.bySemanticsLabel(RegExp('yıldız burada')), findsNothing);
        expect(find.text('Yıldız bu kez buradaydı.'), findsNothing);
        expect(find.byType(AtlasPrimaryButton), findsNothing);
        expect(find.bySemanticsLabel('Yeniden oyna'), findsNothing);
        await tester.pump(const Duration(milliseconds: 1));
        expect(find.text('Yıldız bu kez buradaydı.'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Ay taşı 3, yıldız burada'),
          findsOneWidget,
        );
        expect(find.byType(AtlasPrimaryButton), findsOneWidget);
        final revealedPixels = await _stonePixels(tester, 2);
        expect(revealedPixels, isNot(orderedEquals(initialPixels[2])));
        await tester.pump(const Duration(milliseconds: 375));
        expect(
          await _stonePixels(tester, 2),
          isNot(orderedEquals(revealedPixels)),
          reason: 'A brief glow follows the complete reveal.',
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(await _stonePixels(tester, 2), orderedEquals(revealedPixels));
        expect(tester.hasRunningAnimations, false);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      }
    },
  );

  testWidgets('reduced motion reveals immediately with no glow animation', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _app(
          disableAnimations: true,
          newRound: () => IntuitionRound(random: _FixedRandom(1)),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('moon-stone-1')));
      await tester.pump();
      expect(find.text('Yıldız beliriyor…'), findsNothing);
      expect(find.text('Bu tur yıldızı buldun.'), findsOneWidget);
      expect(find.bySemanticsLabel('Ay taşı 2, yıldız burada'), findsOneWidget);
      expect(find.byType(AtlasPrimaryButton), findsOneWidget);
      final pixels = await _stonePixels(tester, 1);
      await tester.pump(const Duration(milliseconds: 375));
      expect(await _stonePixels(tester, 1), orderedEquals(pixels));
      expect(tester.hasRunningAnimations, false);
      await tester.tap(find.text('Yeniden oyna'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('yıldız burada')), findsNothing);
      expect(find.byType(AtlasPrimaryButton), findsNothing);
      expect(find.byType(Card), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  for (final duringGlow in [false, true]) {
    testWidgets(
      'enabling reduced motion ${duringGlow ? 'during glow stops it' : 'during wait reveals immediately'}',
      (tester) async {
        final round = IntuitionRound(random: _FixedRandom(0));
        await tester.pumpWidget(_app(newRound: () => round));
        await tester.tap(find.byKey(const ValueKey('moon-stone-0')));
        await tester.pump();
        await tester.pump(
          duringGlow
              ? const Duration(milliseconds: 3375)
              : const Duration(seconds: 1),
        );
        if (duringGlow) {
          await tester.pump(const Duration(milliseconds: 200));
        } else {
          expect(find.text('Bu tur yıldızı buldun.'), findsNothing);
        }
        await tester.pumpWidget(
          _app(newRound: () => round, disableAnimations: true),
        );
        expect(round.selected, 0);
        expect(find.text('Bu tur yıldızı buldun.'), findsOneWidget);
        expect(find.byType(AtlasPrimaryButton), findsOneWidget);
        final pixels = await _stonePixels(tester, 0);
        await tester.pump(const Duration(milliseconds: 375));
        expect(await _stonePixels(tester, 0), orderedEquals(pixels));
        await tester.pump(const Duration(seconds: 3));
        expect(await _stonePixels(tester, 0), orderedEquals(pixels));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }

  testWidgets('leaving during the wait cancels the reveal', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.byKey(const ValueKey('moon-stone-0')));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  for (final config in [
    (const Size(390, 844), 1.0),
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 2.0),
  ]) {
    testWidgets('compact stable stage and reachable replay at $config', (
      tester,
    ) async {
      tester.view.physicalSize = config.$1;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = config.$2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      var rounds = 0;
      final boundary = GlobalKey();
      await tester.pumpWidget(
        _app(
          boundary: boundary,
          newRound: () {
            rounds++;
            return IntuitionRound(random: _FixedRandom(rounds == 1 ? 0 : 2));
          },
        ),
      );
      await tester.pumpAndSettle();
      final prefix =
          'intuition-${config.$1.width.toInt()}-${config.$1.height.toInt()}-${config.$2}';
      await _capture(tester, boundary, '$prefix-initial');
      final stones = [
        for (var i = 0; i < 3; i++) find.byKey(ValueKey('moon-stone-$i')),
      ];
      await tester.ensureVisible(stones.first);
      await tester.pumpAndSettle();
      final initialRects = stones.map(tester.getRect).toList();
      final stage = find.byKey(const ValueKey('moon-intuition-stage'));
      final resultSlot = find.byKey(const ValueKey('moon-intuition-result'));
      final replaySlot = find.byKey(const ValueKey('moon-intuition-replay'));
      final stageRect = tester.getRect(stage);
      final initialResultRect = tester.getRect(resultSlot);
      final initialReplayRect = tester.getRect(replaySlot);
      final scrollPosition = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      final initialScrollOffset = scrollPosition.pixels;
      void expectStableStage(String state) {
        for (var i = 0; i < stones.length; i++) {
          expect(
            tester.getRect(stones[i]),
            initialRects[i],
            reason: 'Stone ${i + 1} moved during $state',
          );
        }
        expect(tester.getRect(resultSlot), initialResultRect);
        expect(tester.getRect(replaySlot), initialReplayRect);
        expect(scrollPosition.pixels, initialScrollOffset);
      }

      expect(find.text(_intro), findsOneWidget);
      expect(find.byType(Card), findsNothing);
      expect(find.byType(AtlasPrimaryButton), findsNothing);
      expect(
        find.descendant(of: replaySlot, matching: find.byType(Focus)),
        findsNothing,
      );
      final instructionRect = tester.getRect(find.text(_intro));
      expect(stageRect.top - instructionRect.bottom, closeTo(20, .01));
      expect(stageRect.height, closeTo(initialRects.first.height, .01));
      expect(initialResultRect.top - stageRect.bottom, closeTo(12, .01));
      expect(
        initialReplayRect.top - initialResultRect.bottom,
        closeTo(12, .01),
      );
      expect(initialRects.first.width, lessThanOrEqualTo(112));
      if (config.$2 == 1) {
        expect(scrollPosition.maxScrollExtent, 0);
        expect(initialResultRect.bottom, lessThan(config.$1.height - 28));
      } else {
        expect(scrollPosition.maxScrollExtent, greaterThan(0));
      }
      for (final stone in stones) {
        final rect = tester.getRect(stone);
        expect(rect.width, greaterThanOrEqualTo(48));
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(config.$1.width));
        expect(stone.hitTestable(), findsOneWidget);
      }
      await tester.tap(stones.first);
      await tester.pump();
      expect(find.text('Yıldız beliriyor…'), findsOneWidget);
      expectStableStage('selection');
      await tester.pump(const Duration(milliseconds: 2999));
      expect(find.text('Bu tur yıldızı buldun.'), findsNothing);
      expect(find.byType(AtlasPrimaryButton), findsNothing);
      expectStableStage('waiting');
      await _capture(tester, boundary, '$prefix-waiting');
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('Bu tur yıldızı buldun.'), findsOneWidget);
      expect(find.byType(AtlasPrimaryButton), findsOneWidget);
      expectStableStage('result');
      await tester.pump(const Duration(milliseconds: 800));
      final textRect = tester.getRect(find.text('Bu tur yıldızı buldun.'));
      expect(textRect.left, greaterThanOrEqualTo(initialResultRect.left + 18));
      expect(textRect.right, lessThanOrEqualTo(initialResultRect.right - 18));
      expect(textRect.top, greaterThanOrEqualTo(initialResultRect.top + 16));
      expect(textRect.bottom, lessThanOrEqualTo(initialResultRect.bottom - 16));
      final replayTextRect = tester.getRect(find.text('Yeniden oyna'));
      expect(replayTextRect.top, greaterThanOrEqualTo(initialReplayRect.top));
      expect(
        replayTextRect.bottom,
        lessThanOrEqualTo(initialReplayRect.bottom),
      );
      await _capture(tester, boundary, '$prefix-result');
      await tester.ensureVisible(resultSlot);
      await tester.pumpAndSettle();
      final appBarBottom = tester.getRect(find.byType(AppBar)).bottom;
      expect(
        tester.getRect(resultSlot).top,
        greaterThanOrEqualTo(appBarBottom),
      );
      expect(
        tester.getRect(resultSlot).bottom,
        lessThanOrEqualTo(config.$1.height),
      );
      await _capture(tester, boundary, '$prefix-result-card');
      await tester.ensureVisible(find.text('Yeniden oyna'));
      await tester.pumpAndSettle();
      expect(find.text('Yeniden oyna').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capture(tester, boundary, '$prefix-result-actions');
      await tester.tap(find.text('Yeniden oyna'));
      await tester.pumpAndSettle();
      expect(rounds, 2);
      expect(find.text('Bu tur yıldızı buldun.'), findsNothing);
      expect(find.text('Yeniden oyna'), findsNothing);
      expect(find.byType(Card), findsNothing);
      scrollPosition.jumpTo(initialScrollOffset);
      await tester.pumpAndSettle();
      expectStableStage('replay');
      await tester.tap(stones.first);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Yıldız bu kez buradaydı.'), findsOneWidget);
      expectStableStage('second round result');
      final longerResult = tester.getRect(
        find.text('Yıldız bu kez buradaydı.'),
      );
      expect(
        longerResult.top,
        greaterThanOrEqualTo(initialResultRect.top + 16),
      );
      expect(
        longerResult.bottom,
        lessThanOrEqualTo(initialResultRect.bottom - 16),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }
}
