import 'dart:typed_data';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/src/atlas_design.dart';
import 'package:atlas_contribution_app/src/moon/lantern_lake_scene.dart';
import 'package:atlas_contribution_app/src/moon/moon_extras_pages.dart';
import 'package:atlas_contribution_app/src/moon/wish_store.dart';

Finder get _paint => find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is LanternLakePainter,
);
LanternLakePainter _painter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_paint).painter! as LanternLakePainter;

Widget _app({
  bool reduced = false,
  bool tickers = true,
  bool released = true,
  bool lit = false,
  double progress = .5,
  GlobalKey<NavigatorState>? navigator,
}) => MaterialApp(
  navigatorKey: navigator,
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: Scaffold(
        body: TickerMode(
          enabled: tickers,
          child: Center(
            child: SizedBox(
              width: 360,
              child: LanternLakeScene(
                journey: AlwaysStoppedAnimation(progress),
                released: released,
                lit: lit,
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

// A continuous lake clock deliberately never settles. Give asset IO and shader
// compilation a bounded opportunity to finish without waiting for idle frames.
Future<void> _loaded(WidgetTester tester) async {
  for (var i = 0; i < 150; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    if (_paint.evaluate().isNotEmpty) {
      final painter = _painter(tester);
      if (painter.image != null && painter.shaderReady) return;
    }
  }
  expect(_painter(tester).image, isNotNull, reason: 'Bundled lake must load');
  expect(
    _painter(tester).shaderReady,
    true,
    reason:
        'Water shader must compile and load, rather than silently fall back',
  );
}

Future<Uint8List> _pixels(
  WidgetTester tester,
  LanternLakePainter loaded,
  double water, {
  bool still = false,
  bool released = false,
  double journey = .5,
  double ignition = 1,
  bool waterOnly = false,
  String? capture,
  Size size = const Size(360, 230),
}) async {
  final result = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    if (waterOnly) {
      // Independent terminal reference: draw the bundled lake and its shader,
      // without invoking any lantern, reflection or finale painting branch.
      final texture = loaded.image!;
      final imageSize = Size(
        texture.width.toDouble(),
        texture.height.toDouble(),
      );
      final fitted = applyBoxFit(BoxFit.cover, imageSize, size);
      final source = Alignment.bottomCenter.inscribe(
        fitted.source,
        Offset.zero & imageSize,
      );
      if (still) {
        canvas.drawImageRect(
          texture,
          source,
          Offset.zero & size,
          Paint()..filterQuality = FilterQuality.low,
        );
      } else {
        final shader = loaded.shader!
          ..setFloat(0, size.width)
          ..setFloat(1, size.height)
          ..setFloat(2, water * 24)
          ..setFloat(3, 1)
          ..setFloat(4, source.left / imageSize.width)
          ..setFloat(5, source.top / imageSize.height)
          ..setFloat(6, source.width / imageSize.width)
          ..setFloat(7, source.height / imageSize.height)
          ..setImageSampler(0, texture, filterQuality: FilterQuality.low);
        canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
      }
    } else {
      LanternLakePainter(
        image: loaded.image,
        shader: loaded.shader,
        water: AlwaysStoppedAnimation(water),
        journey: AlwaysStoppedAnimation(journey),
        released: released,
        still: still,
        ignition: AlwaysStoppedAnimation(ignition),
      ).paint(canvas, size);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      size.width.round(),
      size.height.round(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final copy = Uint8List.fromList(bytes!.buffer.asUint8List());
    final out = Platform.environment['ATLAS_LANTERN_CAPTURE_DIR'];
    if (capture != null && out != null) {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory(out).create(recursive: true);
      await File('$out/$capture.png').writeAsBytes(png!.buffer.asUint8List());
    }
    image.dispose();
    picture.dispose();
    return copy;
  });
  return result!;
}

int _differentPixels(Uint8List first, Uint8List second, int top, int bottom) {
  var count = 0;
  for (var y = top; y < bottom; y++) {
    for (var x = 0; x < 360; x++) {
      final offset = (y * 360 + x) * 4;
      for (var channel = 0; channel < 4; channel++) {
        if (first[offset + channel] != second[offset + channel]) {
          count++;
          break;
        }
      }
    }
  }
  return count;
}

List<int> _lanternBody(Uint8List pixels) => [
  for (var y = 84; y < 165; y++)
    for (var x = 120; x < 212; x++)
      for (var channel = 0; channel < 4; channel++)
        pixels[(y * 360 + x) * 4 + channel],
];

Widget _wishApp(WishStore store, ValueNotifier<bool> reduced) => MaterialApp(
  theme: atlasTheme(),
  home: Builder(
    builder: (context) => ValueListenableBuilder<bool>(
      valueListenable: reduced,
      builder: (context, value, _) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: value),
        child: WishLanternPage(store: store),
      ),
    ),
  ),
);

Future<void> _releaseWish(WidgetTester tester, {bool save = false}) async {
  await tester.enterText(find.byType(TextField), 'Sentetik animasyon dileği');
  if (save) {
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(find.byType(CheckboxListTile));
  }
  await tester.ensureVisible(find.text('Feneri göle bırak'));
  await tester.pump();
  await tester.tap(find.text('Feneri göle bırak'));
  for (var i = 0; i < 50; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    if (_paint.evaluate().isNotEmpty && _painter(tester).released) return;
  }
  fail('Synthetic wish release did not complete');
}

FadeTransition _closingFade(WidgetTester tester) =>
    tester.widget<FadeTransition>(
      find.byWidgetPredicate(
        (widget) => widget is FadeTransition && widget.alwaysIncludeSemantics,
      ),
    );

void main() {
  testWidgets(
    'preview lights, clears and enters the same released lantern without restarting the lake',
    (tester) async {
      await tester.pumpWidget(_app(released: false));
      await _loaded(tester);
      final sceneState = tester.state(find.byType(LanternLakeScene));
      final initial = _painter(tester);
      final water = initial.water;
      expect(initial.ignition.value, 0);
      final unlit = await _pixels(
        tester,
        initial,
        .2,
        ignition: 0,
        capture: 'lantern-preview-unlit',
      );
      await tester.pumpWidget(_app(released: false, lit: true));
      await tester.pump(const Duration(milliseconds: 150));
      expect(_painter(tester).ignition.value, greaterThan(0));
      expect(_painter(tester).ignition.value, lessThan(1));
      await tester.pump(const Duration(milliseconds: 150));
      expect(_painter(tester).ignition.value, 1);
      expect(tester.state(find.byType(LanternLakeScene)), same(sceneState));
      expect(_painter(tester).water, same(water));
      final lit = await _pixels(
        tester,
        _painter(tester),
        .2,
        journey: 0,
        capture: 'lantern-preview-lit',
      );
      expect(_differentPixels(unlit, lit, 75, 230), greaterThan(500));
      expect(_differentPixels(unlit, lit, 0, 70), 0);
      await tester.pumpWidget(_app(released: false));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_painter(tester).ignition.value, 0);
      final cleared = await _pixels(tester, _painter(tester), .2, ignition: 0);
      expect(cleared, orderedEquals(unlit));
      await tester.pumpWidget(_app(released: false, lit: true));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(_app(released: true, progress: 0));
      expect(_painter(tester).ignition.value, 1);
      expect(_painter(tester).water, same(water));
      final released = await _pixels(
        tester,
        _painter(tester),
        .2,
        released: true,
        journey: 0,
        capture: 'lantern-preview-release-entry',
      );
      expect(_lanternBody(released), orderedEquals(_lanternBody(lit)));
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets(
    'typing only changes local light, keeps editing focus and retains length semantics',
    (tester) async {
      final temp = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('atlas-wish-light-'),
      ))!;
      final store = WishStore(Directory('${temp.path}/wishes'));
      final reduced = ValueNotifier(false);
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(_wishApp(store, reduced));
        await _loaded(tester);
        final field = find.byType(TextField);
        final lakeState = tester.state(find.byType(LanternLakeScene));
        final water = _painter(tester).water;
        expect(find.text('0 / 4000'), findsNothing);
        await tester.enterText(field, '   ');
        await tester.pump(const Duration(milliseconds: 300));
        expect(_painter(tester).ignition.value, 0);
        await tester.enterText(field, 'Sentetik dilek');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(_painter(tester).ignition.value, inExclusiveRange(0, 1));
        await tester.pump(const Duration(milliseconds: 150));
        expect(_painter(tester).ignition.value, 1);
        expect(tester.widget<TextField>(field).focusNode!.hasFocus, true);
        await tester.enterText(field, '');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(_painter(tester).ignition.value, 0);
        await tester.enterText(field, 'a');
        await tester.pump();
        await tester.enterText(field, '');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(_painter(tester).ignition.value, 0);
        await tester.enterText(field, 'a' * 3499);
        await tester.pump();
        expect(find.text('3499 / 4000'), findsNothing);
        var data = tester
            .getSemantics(find.byType(EditableText))
            .getSemanticsData();
        expect(data.maxValueLength, 4000);
        expect(data.currentValueLength, 3499);
        await tester.enterText(field, 'a' * 3500);
        await tester.pump();
        expect(find.text('3500 / 4000'), findsOneWidget);
        await tester.enterText(field, 'a' * 4001);
        await tester.pump();
        expect(tester.widget<TextField>(field).controller!.text.length, 4000);
        data = tester
            .getSemantics(find.byType(EditableText))
            .getSemanticsData();
        expect(data.maxValueLength, 4000);
        expect(data.currentValueLength, 4000);
        expect(tester.state(find.byType(LanternLakeScene)), same(lakeState));
        expect(_painter(tester).water, same(water));
        await tester.runAsync(
          () async => expect(await store.directory.exists(), false),
        );
        reduced.value = true;
        await tester.pump();
        expect(_painter(tester).ignition.value, 1);
        await tester.enterText(field, '');
        await tester.pump();
        expect(_painter(tester).ignition.value, 0);
        await tester.enterText(field, 'Yeni bir dilek');
        await tester.pump();
        expect(_painter(tester).ignition.value, 1);
        await _releaseWish(tester);
        expect(_painter(tester).ignition.value, 1);
        expect(find.byType(TextField), findsNothing);
        expect(
          tester.widget<LanternLakeScene>(find.byType(LanternLakeScene)).lit,
          true,
        );
        await tester.runAsync(
          () async => expect(await store.directory.exists(), false),
        );
      } finally {
        semantics.dispose();
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        reduced.dispose();
        await tester.runAsync(() => temp.delete(recursive: true));
      }
    },
  );

  testWidgets(
    'save failure keeps the lit draft and restores editing focus for retry',
    (tester) async {
      final temp = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('atlas-wish-light-failure-'),
      ))!;
      final blocker = File('${temp.path}/blocked');
      await tester.runAsync(() => blocker.writeAsString('block'));
      final reduced = ValueNotifier(false);
      try {
        await tester.pumpWidget(
          _wishApp(WishStore(Directory('${blocker.path}/wishes')), reduced),
        );
        await _loaded(tester);
        await tester.ensureVisible(find.byType(CheckboxListTile));
        await tester.pump();
        await tester.tap(find.byType(CheckboxListTile));
        await tester.enterText(find.byType(TextField), 'Sentetik hata dileği');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(_painter(tester).ignition.value, 1);
        expect(
          tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
          true,
        );
        await tester.ensureVisible(find.text('Feneri göle bırak'));
        await tester.pump();
        final privacy = find.text(
          'Yalnız seçersen bu telefondaki defterine kaydolur.',
        );
        expect(
          tester.getRect(privacy).top,
          greaterThanOrEqualTo(
            tester.getRect(find.byType(CheckboxListTile)).bottom,
          ),
        );
        expect(
          tester.getRect(privacy).bottom,
          lessThan(tester.getRect(find.text('Feneri göle bırak')).top),
        );
        await tester.tap(find.text('Feneri göle bırak'));
        final error = find.text(
          'Dileğin kaydedilemedi. Yazdıkların burada; yeniden deneyebilirsin.',
        );
        for (var i = 0; i < 50 && error.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 20));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
        }
        await tester.pump();
        expect(error, findsOneWidget);
        final editor = tester.widget<TextField>(find.byType(TextField));
        expect(editor.controller!.text, 'Sentetik hata dileği');
        expect(editor.enabled, true);
        expect(editor.focusNode!.hasFocus, true);
        expect(_painter(tester).released, false);
        expect(_painter(tester).ignition.value, 1);
        await tester.ensureVisible(find.byType(CheckboxListTile));
        await tester.pump();
        await tester.tap(find.byType(CheckboxListTile));
        await _releaseWish(tester);
        expect(_painter(tester).released, true);
        expect(_painter(tester).ignition.value, 1);
        await tester.runAsync(
          () async => expect(await blocker.readAsString(), 'block'),
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        reduced.dispose();
        await tester.runAsync(() => temp.delete(recursive: true));
      }
    },
  );

  testWidgets('preview ignition pauses under another route and in background', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(_app(released: false, navigator: navigator));
    await _loaded(tester);
    await tester.pumpWidget(
      _app(released: false, lit: true, navigator: navigator),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final ignition = _painter(tester).ignition as AnimationController;
    expect(ignition.value, inExclusiveRange(0, 1));
    final pushed = navigator.currentState!.push<void>(
      MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Cover'))),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final stopped = ignition.value;
    expect(ignition.isAnimating, false);
    await tester.pump(const Duration(seconds: 3));
    expect(ignition.value, stopped);
    navigator.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await pushed;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final background = ignition.value;
    await tester.pump(const Duration(seconds: 3));
    expect(ignition.value, background);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(ignition.value, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'tall responsive lake keeps the shore still and finishes without an overlay',
    (tester) async {
      await tester.pumpWidget(_app(released: false));
      await _loaded(tester);
      final loaded = _painter(tester);
      const size = Size(360, 360);
      final first = await _pixels(tester, loaded, .05, size: size);
      final later = await _pixels(tester, loaded, .37, size: size);
      expect(
        _differentPixels(first, later, 0, 150),
        0,
        reason: 'The taller crop includes land through roughly row 144',
      );
      expect(_differentPixels(first, later, 210, 355), greaterThan(500));
      final still = await _pixels(
        tester,
        loaded,
        0,
        still: true,
        waterOnly: true,
        size: size,
      );
      final completed = await _pixels(
        tester,
        loaded,
        0,
        still: true,
        released: true,
        journey: 1,
        size: size,
      );
      expect(
        completed,
        orderedEquals(still),
        reason: 'Reduced motion completes directly to the unchanged lake',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  test('journey reaches a distant pose before the final three seconds', () {
    const size = Size(360, 230);
    final near = LanternMotion.pose(size, 0, 0, still: true);
    final middle = LanternMotion.pose(
      size,
      LanternMotion.finaleStart / 2,
      6,
      still: true,
    );
    final far = LanternMotion.pose(
      size,
      LanternMotion.finaleStart,
      12,
      still: true,
    );
    expect(near.contact.dy, greaterThan(middle.contact.dy));
    expect(middle.contact.dy, greaterThan(far.contact.dy));
    expect(near.scale, greaterThan(middle.scale));
    expect(middle.scale, greaterThan(far.scale));
    expect(
      far.scale,
      greaterThan(.2),
      reason: 'The distant body is still readable before the finale starts',
    );
    expect(far.light, greaterThan(0));
    final straightMiddleX = (near.contact.dx + far.contact.dx) / 2;
    expect((middle.contact.dx - straightMiddleX).abs(), greaterThan(.5));
    expect(LanternMotion.pose(size, -1, 0, still: true).contact, near.contact);
    expect(LanternMotion.pose(size, 1, 15, still: true).contact, far.contact);
    expect(LanternMotion.pose(size, 2, 15, still: true).contact, far.contact);
  });

  test(
    'finale lifts light only in the last three seconds and dissolves completely',
    () {
      expect(LanternMotion.finaleStart * 15, 12);
      for (final progress in [-1.0, 0.0, .4, .79, .8]) {
        final pose = LanternMotion.finalePose(progress);
        expect(LanternMotion.finaleProgress(progress), 0);
        expect(pose.bodyOpacity, 1);
        expect(pose.reflectionOpacity, 1);
        expect(pose.lightOpacity, 0);
        expect(pose.lift, 0);
      }
      final early = LanternMotion.finalePose(.85);
      final middle = LanternMotion.finalePose(.9);
      final late = LanternMotion.finalePose(.95);
      expect(middle.lift, greaterThan(early.lift));
      expect(late.lift, greaterThan(middle.lift));
      expect(early.bodyOpacity, greaterThan(middle.bodyOpacity));
      expect(middle.bodyOpacity, greaterThan(late.bodyOpacity));
      expect(early.reflectionOpacity, greaterThan(middle.reflectionOpacity));
      expect(middle.reflectionOpacity, greaterThan(late.reflectionOpacity));
      expect(middle.lightOpacity, greaterThan(0));
      expect(late.lightOpacity, greaterThan(0));
      for (final progress in [1.0, 1.2, 2.0]) {
        final completed = LanternMotion.finalePose(progress);
        expect(LanternMotion.finaleProgress(progress), 1);
        expect(completed.lift, inInclusiveRange(18, 30));
        expect(completed.bodyOpacity, 0);
        expect(completed.reflectionOpacity, 0);
        expect(completed.lightOpacity, 0);
      }
    },
  );

  test('the 24-second water loop never restarts the completed journey', () {
    const size = Size(360, 230);
    final near = LanternMotion.pose(size, 0, 0);
    final first = LanternMotion.pose(size, 1, 0);
    for (final seconds in [24.0, 48.0, 72.0]) {
      final next = LanternMotion.pose(size, 1, seconds);
      expect((next.contact - first.contact).distance, lessThan(.000001));
      expect(next.scale, first.scale);
      expect(next.tilt, closeTo(first.tilt, .000001));
      expect(next.light, closeTo(first.light, .000001));
      expect(next.contact.dy, lessThan(near.contact.dy - size.height * .3));
    }
    final beforeSeam = LanternMotion.pose(size, 1, 24 - .000001);
    expect((beforeSeam.contact - first.contact).distance, lessThan(.00001));
    final stillA = LanternMotion.pose(size, 1, 0, still: true);
    final stillB = LanternMotion.pose(size, 1, 17.4, still: true);
    expect(stillA.contact, stillB.contact);
    expect(stillA.tilt, 0);
    expect(stillA.light, stillB.light);
  });

  testWidgets('late light rises above the body and leaves only moving water', (
    tester,
  ) async {
    await tester.pumpWidget(_app(progress: .8));
    await _loaded(tester);
    final loaded = _painter(tester);
    final lake = await _pixels(tester, loaded, 0, waterOnly: true);
    final frames = <double, Uint8List>{};
    for (final progress in [.8, .9, .95, 1.0]) {
      frames[progress] = await _pixels(
        tester,
        loaded,
        0,
        released: true,
        journey: progress,
        capture: 'lantern-finale-${(progress * 100).round()}',
      );
    }
    expect(_differentPixels(lake, frames[.8]!, 25, 140), greaterThan(50));
    final distant = LanternMotion.pose(const Size(360, 230), .8, 0);
    final aboveBodyHalo = (distant.contact.dy - 78 * distant.scale - 3).floor();
    expect(
      _differentPixels(lake, frames[.8]!, 0, aboveBodyHalo),
      0,
      reason: 'The opaque body has no detached light before 12 seconds',
    );
    expect(
      _differentPixels(lake, frames[.9]!, 0, aboveBodyHalo),
      greaterThan(5),
      reason:
          'The actual raster must contain light above the original body halo',
    );
    expect(
      _differentPixels(
        lake,
        frames[.95]!,
        0,
        (distant.contact.dy - 39).floor(),
      ),
      greaterThan(1),
      reason: 'Late light reaches a higher band as the pure lift increases',
    );
    expect(
      frames[1],
      orderedEquals(lake),
      reason: 'No body, light, reflection or wake may survive completion',
    );
    final overshoot = await _pixels(
      tester,
      loaded,
      0,
      released: true,
      journey: 1.5,
    );
    expect(overshoot, orderedEquals(frames[1]!));
    final laterWater = await _pixels(
      tester,
      loaded,
      .3,
      released: true,
      journey: 1,
    );
    final laterLake = await _pixels(tester, loaded, .3, waterOnly: true);
    expect(laterWater, orderedEquals(laterLake));
    expect(_differentPixels(frames[1]!, laterWater, 70, 220), greaterThan(500));
    expect(_differentPixels(frames[1]!, laterWater, 0, 23), 0);
    final reducedLake = await _pixels(
      tester,
      loaded,
      0,
      still: true,
      waterOnly: true,
    );
    final reducedJourney = await _pixels(
      tester,
      loaded,
      .3,
      still: true,
      released: true,
      journey: .4,
    );
    expect(reducedJourney, orderedEquals(reducedLake));
    final waterClock = loaded.water as AnimationController;
    expect(waterClock.isAnimating, true);
    await tester.pumpWidget(_app(progress: 1));
    expect(_painter(tester).water, same(waterClock));
    final completedClock = waterClock.value;
    await tester.pump(const Duration(seconds: 1));
    expect(waterClock.value, greaterThan(completedClock));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('real shader keeps the shore still while water pixels change', (
    tester,
  ) async {
    await tester.pumpWidget(_app(released: false));
    await _loaded(tester);
    final loaded = _painter(tester);
    final first = await _pixels(tester, loaded, .05);
    final later = await _pixels(tester, loaded, .37);
    expect(_differentPixels(first, later, 0, 23), 0);
    expect(
      _differentPixels(first, later, 70, 220),
      greaterThan(500),
      reason: 'Refraction must visibly animate the lake texture',
    );
    final stillFirst = await _pixels(
      tester,
      loaded,
      .05,
      still: true,
      released: true,
    );
    final stillLater = await _pixels(
      tester,
      loaded,
      .8,
      still: true,
      released: true,
    );
    expect(stillFirst, orderedEquals(stillLater));
    if (Platform.environment['ATLAS_LANTERN_CAPTURE_DIR'] != null) {
      for (final progress in [0.0, .05, .2, .5, .8, .9, .95, 1.0]) {
        await _pixels(
          tester,
          loaded,
          progress * 15 / 24,
          released: true,
          journey: progress,
          capture: 'lantern-stage-${(progress * 100).round()}',
        );
      }
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'TickerMode and reduced motion stop the water and resume without a jump',
    (tester) async {
      await tester.pumpWidget(_app());
      await _loaded(tester);
      var painter = _painter(tester);
      final clock = painter.water as AnimationController;
      expect(clock.isAnimating, true);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(_app(tickers: false));
      final stopped = clock.value;
      expect(clock.isAnimating, false);
      await tester.pump(const Duration(seconds: 7));
      expect(clock.value, stopped);
      await tester.pumpWidget(_app());
      expect(clock.isAnimating, true);
      expect(clock.value, closeTo(stopped, .000001));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(_app(reduced: true));
      painter = _painter(tester);
      expect(painter.still, true);
      expect(clock.isAnimating, false);
      final reducedValue = clock.value;
      await tester.pump(const Duration(seconds: 7));
      expect(clock.value, reducedValue);
      await tester.pumpWidget(_app());
      expect(_painter(tester).still, false);
      expect(clock.isAnimating, true);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a covering route pauses the lake and popping resumes its existing clock',
    (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(_app(navigator: navigator));
      await _loaded(tester);
      final clock = _painter(tester).water as AnimationController;
      await tester.pump(const Duration(seconds: 2));
      final pushed = navigator.currentState!.push<void>(
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: Text('Synthetic covering page')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(clock.isAnimating, false);
      final stopped = clock.value;
      await tester.pump(const Duration(seconds: 8));
      expect(clock.value, stopped);
      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await pushed;
      expect(clock.isAnimating, true);
      expect(clock.value, greaterThanOrEqualTo(stopped));
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('background lifecycle pauses and resuming continues the lake', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(_app());
    await _loaded(tester);
    final clock = _painter(tester).water as AnimationController;
    await tester.pump(const Duration(seconds: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(clock.isAnimating, false);
    final stopped = clock.value;
    await tester.pump(const Duration(seconds: 8));
    expect(clock.value, stopped);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(clock.isAnimating, true);
    expect(clock.value, closeTo(stopped, .000001));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'disposing before asynchronous assets finish leaves no active frame callback',
    (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpWidget(const SizedBox());
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'real wish journey pauses under Dileklerim and in background without repeating the save',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final temp = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('atlas-journey-parent-'),
      ))!;
      final store = WishStore(Directory('${temp.path}/wishes'));
      final reduced = ValueNotifier(false);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        reduced.dispose();
        await tester.runAsync(() => temp.delete(recursive: true));
      });
      await tester.pumpWidget(_wishApp(store, reduced));
      await _loaded(tester);
      await _releaseWish(tester, save: true);
      final journey = _painter(tester).journey as AnimationController;
      expect(journey.isAnimating, true);
      await tester.pump(const Duration(seconds: 7));
      expect(journey.value, inExclusiveRange(.4, .6));
      await tester.ensureVisible(find.text('Dileklerim'));
      await tester.pump();
      await tester.tap(find.text('Dileklerim'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(WishJournalPage), findsOneWidget);
      for (
        var i = 0;
        i < 50 && find.text('Sentetik animasyon dileği').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(find.text('Sentetik animasyon dileği'), findsOneWidget);
      expect(journey.isAnimating, false);
      final underJournal = journey.value;
      await tester.pump(const Duration(seconds: 8));
      expect(journey.value, underJournal);
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(journey.isAnimating, true);
      expect(journey.value, greaterThanOrEqualTo(underJournal));
      expect(journey.value, lessThan(underJournal + .05));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(journey.isAnimating, false);
      final inBackground = journey.value;
      await tester.pump(const Duration(seconds: 8));
      expect(journey.value, inBackground);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(journey.isAnimating, true);
      expect(journey.value, closeTo(inBackground, .000001));
      await tester.runAsync(() async {
        final saved = await WishStore(store.directory).entries();
        expect(saved, hasLength(1));
        expect(saved.single.text, 'Sentetik animasyon dileği');
      });
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'real wish reduced motion reveals the completed journey and closing immediately or mid-flight',
    (tester) async {
      final temp = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('atlas-journey-reduced-'),
      ))!;
      final reduced = ValueNotifier(true);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        reduced.dispose();
        await tester.runAsync(() => temp.delete(recursive: true));
      });
      final first = WishStore(Directory('${temp.path}/initially-reduced'));
      await tester.pumpWidget(_wishApp(first, reduced));
      await _loaded(tester);
      await _releaseWish(tester);
      var painter = _painter(tester);
      var journey = painter.journey as AnimationController;
      expect(journey.value, 1);
      expect(journey.isAnimating, false);
      expect(painter.still, true);
      expect(_closingFade(tester).opacity.value, 1);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      reduced.value = false;
      final second = WishStore(Directory('${temp.path}/changed-mid-flight'));
      await tester.pumpWidget(_wishApp(second, reduced));
      await _loaded(tester);
      await _releaseWish(tester);
      painter = _painter(tester);
      journey = painter.journey as AnimationController;
      await tester.pump(const Duration(seconds: 3));
      expect(journey.value, inExclusiveRange(0, 1));
      expect(journey.isAnimating, true);
      expect(_closingFade(tester).opacity.value, inExclusiveRange(0, 1));
      reduced.value = true;
      await tester.pump();
      expect(journey.value, 1);
      expect(journey.isAnimating, false);
      expect(_painter(tester).still, true);
      expect(_closingFade(tester).opacity.value, 1);
      reduced.value = false;
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(journey.value, 1);
      expect(journey.isAnimating, false);
      await tester.runAsync(() async {
        expect(await first.directory.exists(), false);
        expect(await second.directory.exists(), false);
      });
      expect(tester.takeException(), isNull);
    },
  );
}
