import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../atlas_palette.dart';

/// One continuous, device-local lake clock. The journey itself never loops.
class LanternLakeScene extends StatefulWidget {
  const LanternLakeScene({
    required this.journey,
    required this.released,
    this.lit = false,
    this.height = 230,
    super.key,
  });
  final Animation<double> journey;
  final bool released;
  final bool lit;
  final double height;
  @override
  State<LanternLakeScene> createState() => _LanternLakeSceneState();
}

class _LanternLakeSceneState extends State<LanternLakeScene>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final _water = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );
  late final _ignition = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: widget.lit || widget.released ? 1 : 0,
  );
  ImageStream? _stream;
  ImageInfo? _image;
  ui.FragmentShader? _shader;
  bool _still = false;
  bool _foreground = true;
  late final _listener = ImageStreamListener((info, _) {
    if (!mounted) {
      info.dispose();
      return;
    }
    setState(() {
      _image?.dispose();
      _image = info;
    });
  });

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _loadShader();
  }

  Future<void> _loadShader() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/lantern_water.frag',
      );
      if (!mounted) return;
      setState(() => _shader = program.fragmentShader());
    } catch (_) {
      // Unsupported renderers retain the photo, vector ripples and reflection.
      // No network, file write, or retry timer is involved.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    final stream = const AssetImage(
      'assets/intro/atlas-welcome-still.jpg',
    ).resolve(createLocalImageConfiguration(context));
    if (_stream?.key != stream.key) {
      _stream?.removeListener(_listener);
      _stream = stream..addListener(_listener);
    }
    _sync();
  }

  @override
  void didUpdateWidget(LanternLakeScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.lit != oldWidget.lit || widget.released != oldWidget.released) {
      _sync();
    }
  }

  void _sync() {
    final visible =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled;
    if (_foreground && visible && !_still) {
      if (!_water.isAnimating) _water.repeat();
      if (widget.lit || widget.released) {
        if ((_ignition.value < 1 || _ignition.isAnimating) &&
            (!_ignition.isAnimating ||
                _ignition.status != AnimationStatus.forward)) {
          _ignition.forward();
        }
      } else if ((_ignition.value > 0 || _ignition.isAnimating) &&
          (!_ignition.isAnimating ||
              _ignition.status != AnimationStatus.reverse)) {
        _ignition.reverse();
      }
    } else {
      _water.stop();
      _ignition.stop();
      if (_still) _ignition.value = widget.lit || widget.released ? 1 : 0;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stream?.removeListener(_listener);
    _image?.dispose();
    _shader?.dispose();
    _water.dispose();
    _ignition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: CustomPaint(
            painter: LanternLakePainter(
              image: _image?.image,
              shader: _shader,
              water: _water,
              journey: widget.journey,
              ignition: _ignition,
              released: widget.released,
              still: _still,
            ),
          ),
        ),
      ),
    ),
  );
}

@immutable
class LanternPose {
  const LanternPose(this.contact, this.scale, this.tilt, this.light);
  final Offset contact;
  final double scale, tilt, light;
}

@immutable
class LanternFinalePose {
  const LanternFinalePose({
    required this.bodyOpacity,
    required this.reflectionOpacity,
    required this.lightOpacity,
    required this.lift,
  });
  final double bodyOpacity, reflectionOpacity, lightOpacity, lift;
}

/// Smooth settling and an asymmetric current, shared by the boat and its light.
/// All water frequencies complete whole cycles in 24 seconds, with no loop seam.
class LanternMotion {
  // The first uninterrupted water row in the bundled welcome illustration.
  static const photoWaterline = .735;
  static const finaleStart = .8;

  static double smooth(double value) {
    final t = value.clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  /// A one-shot, three-second farewell, driven only by the 15-second journey.
  static double finaleProgress(double progress) =>
      smooth((progress - finaleStart) / (1 - finaleStart));

  static LanternFinalePose finalePose(double progress) {
    final phase = finaleProgress(progress);
    if (phase <= 0) {
      return const LanternFinalePose(
        bodyOpacity: 1,
        reflectionOpacity: 1,
        lightOpacity: 0,
        lift: 0,
      );
    }
    if (phase >= 1) {
      return const LanternFinalePose(
        bodyOpacity: 0,
        reflectionOpacity: 0,
        lightOpacity: 0,
        lift: 26,
      );
    }
    return LanternFinalePose(
      bodyOpacity: 1 - smooth(phase / .70),
      reflectionOpacity: 1 - smooth(phase / .85),
      lightOpacity: math.sin(phase * math.pi),
      lift: 26 * phase,
    );
  }

  static LanternPose pose(
    Size size,
    double progress,
    double seconds, {
    bool still = false,
    double waterline = 0,
  }) {
    final p = progress.clamp(0.0, 1.0);
    // Reach the distant water before the light lifts, keeping the float there.
    final travel = smooth((p - .09) / (finaleStart - .09));
    final settle = smooth(p / .10);
    final scale = 1.22 - .94 * travel;
    final phase = seconds / 24 * math.pi * 2;
    final wave = still
        ? 0.0
        : math.sin(phase * 7) * .75 + math.sin(phase * 11 + .7) * .3;
    final tilt = still
        ? 0.0
        : math.sin(phase * 7 + .25) * .025 + math.sin(phase * 3) * .012;
    final light = still
        ? .94
        : .93 + math.sin(phase * 37) * .035 + math.sin(phase * 53 + .8) * .025;
    final destination = math.max(.31, waterline + .09);
    return LanternPose(
      Offset(
        size.width *
            (.46 + .15 * travel + .028 * math.sin(travel * math.pi * 2)),
        size.height * (.80 + (destination - .80) * travel) -
            (1 - settle) * 6 +
            wave * scale,
      ),
      scale,
      tilt,
      light,
    );
  }
}

/// One texture draw for the water; lightweight vector paper, wake and light.
class LanternLakePainter extends CustomPainter {
  LanternLakePainter({
    required this.image,
    required this.shader,
    required this.water,
    required this.journey,
    required this.released,
    required this.still,
    this.ignition = const AlwaysStoppedAnimation(1),
  }) : super(repaint: Listenable.merge([water, journey, ignition]));
  final ui.Image? image;
  final ui.FragmentShader? shader;
  final Animation<double> water, journey, ignition;
  final bool released, still;
  bool get shaderReady => shader != null;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final texture = image;
    final seconds = still ? 0.0 : water.value * 24;
    var waterline = 0.0;
    if (texture == null) {
      canvas.drawRect(bounds, Paint()..color = atlasCoffee);
    } else {
      final imageSize = Size(
        texture.width.toDouble(),
        texture.height.toDouble(),
      );
      final fitted = applyBoxFit(BoxFit.cover, imageSize, size);
      final source = Alignment.bottomCenter.inscribe(
        fitted.source,
        Offset.zero & imageSize,
      );
      waterline =
          ((imageSize.height * LanternMotion.photoWaterline - source.top) /
                  source.height)
              .clamp(0.0, .7);
      final effect = shader;
      if (effect == null) {
        canvas.drawImageRect(
          texture,
          source,
          bounds,
          Paint()..filterQuality = FilterQuality.low,
        );
      } else {
        effect
          ..setFloat(0, size.width)
          ..setFloat(1, size.height)
          ..setFloat(2, seconds)
          ..setFloat(3, still ? 0 : 1)
          ..setFloat(4, source.left / imageSize.width)
          ..setFloat(5, source.top / imageSize.height)
          ..setFloat(6, source.width / imageSize.width)
          ..setFloat(7, source.height / imageSize.height)
          ..setImageSampler(0, texture, filterQuality: FilterQuality.low);
        canvas.drawRect(bounds, Paint()..shader = effect);
      }
    }
    final p = released ? (still ? 1.0 : journey.value.clamp(0.0, 1.0)) : 0.0;
    // Completion is water only. The water clock must never restart the lift.
    if (released && p >= 1) return;
    final motion = LanternMotion.pose(
      size,
      p,
      seconds,
      still: still,
      waterline: waterline,
    );
    final light = Curves.easeInOut.transform(ignition.value.clamp(0, 1));
    final pose = LanternPose(
      motion.contact,
      motion.scale,
      motion.tilt,
      motion.light * light,
    );
    final finale = LanternMotion.finalePose(p);
    if (released) {
      _ripples(
        canvas,
        size,
        p,
        seconds,
        pose,
        waterline,
        finale.reflectionOpacity,
      );
    }
    _reflection(canvas, size, pose, seconds, finale.reflectionOpacity);
    _lantern(canvas, pose, seconds, light, finale.bodyOpacity);
    if (released && finale.lightOpacity > 0) {
      _farewellLight(canvas, pose, finale, p, light);
    }
  }

  void _ripples(
    Canvas canvas,
    Size size,
    double p,
    double seconds,
    LanternPose pose,
    double waterline,
    double opacity,
  ) {
    if (opacity <= 0) return;
    // The two landing rings originate at the first contact, and never repeat.
    for (var i = 0; i < 2; i++) {
      final age = (p * 15 - .4 - i * .6) / 2.8;
      if (age <= 0 || age >= 1) continue;
      final center = Offset(size.width * .46, size.height * .80);
      canvas.drawOval(
        Rect.fromCenter(
          center: center,
          width: 28 + age * 126,
          height: 5 + age * 23,
        ),
        Paint()
          ..color = const Color(0xfff6d59d).withValues(
            alpha: .55 * math.sin(age * math.pi) * (1 - age) * opacity,
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8,
      );
    }
    // Fading, broken wake follows the actual curve behind the hull.
    if (p > .10) {
      for (var i = 1; i < 8; i++) {
        final past = math.max(.09, p - i * .012);
        final point = LanternMotion.pose(
          size,
          past,
          seconds - i * .09,
          waterline: waterline,
        );
        final width = (26 + i * 5) * point.scale;
        final rect = Rect.fromCenter(
          center: point.contact + Offset(0, 2 * point.scale),
          width: width,
          height: (4 + i * .6) * point.scale,
        );
        final paint = Paint()
          ..color = const Color(
            0xfff7d8ad,
          ).withValues(alpha: .20 * (1 - i / 8) * opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .65;
        canvas.drawArc(rect, .13 * math.pi, .65 * math.pi, false, paint);
      }
    }
    if (still) return;
    for (var i = 0; i < 3; i++) {
      final phase = (seconds / 4 + i / 3) % 1;
      final alpha = math.sin(phase * math.pi) * .17 * pose.light * opacity;
      canvas.drawOval(
        Rect.fromCenter(
          center: pose.contact,
          width: (32 + 38 * phase) * pose.scale,
          height: (6 + 8 * phase) * pose.scale,
        ),
        Paint()
          ..color = const Color(0xffffdda2).withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .65,
      );
    }
  }

  void _reflection(
    Canvas canvas,
    Size size,
    LanternPose pose,
    double seconds,
    double opacity,
  ) {
    if (opacity <= 0) return;
    final length = math.min(76 * pose.scale, size.height - pose.contact.dy - 2);
    if (length <= 0) return;
    final phase = seconds / 24 * math.pi * 2;
    final glow = Rect.fromCenter(
      center: pose.contact + Offset(0, length * .3),
      width: 58 * pose.scale,
      height: length * 1.5,
    );
    canvas.drawOval(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(
              0xffffc568,
            ).withValues(alpha: .21 * pose.light * opacity),
            const Color(0x00ffc568),
          ],
        ).createShader(glow),
    );
    for (var i = 0; i < 23; i++) {
      final depth = i / 23;
      final y = pose.contact.dy + 3 * pose.scale + depth * length;
      final wave = still
          ? 0.0
          : math.sin(depth * 24 - phase * 5) * 3.2 * pose.scale;
      final width =
          (23 * (1 - depth) + 4) *
          pose.scale *
          (.72 + .28 * math.sin(depth * 47 + phase * 3));
      final alpha =
          math.pow(1 - depth, 1.4).toDouble() * .62 * pose.light * opacity;
      canvas.drawLine(
        Offset(pose.contact.dx + wave - width / 2, y),
        Offset(pose.contact.dx + wave + width / 2, y),
        Paint()
          ..color = Color.lerp(
            const Color(0xffffe9ae),
            const Color(0xffdca361),
            depth,
          )!.withValues(alpha: alpha)
          ..strokeWidth = math.max(.6, (1.8 - depth) * pose.scale)
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _lantern(
    Canvas canvas,
    LanternPose pose,
    double seconds,
    double light,
    double opacity,
  ) {
    if (opacity <= 0) return;
    canvas.save();
    canvas.translate(pose.contact.dx, pose.contact.dy);
    canvas.rotate(pose.tilt);
    canvas.scale(pose.scale);
    final halo = const Rect.fromLTWH(-53, -78, 106, 104);
    canvas.drawOval(
      halo,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(
              0xffffd18a,
            ).withValues(alpha: .26 * pose.light * opacity),
            const Color(0x00ffd18a),
          ],
        ).createShader(halo),
    );
    canvas.drawOval(
      const Rect.fromLTWH(-29, -1, 58, 7),
      Paint()..color = const Color(0xff211510).withValues(alpha: .45 * opacity),
    );
    // Thin wooden float: the light sits on the water rather than in the air.
    final boat = Path()
      ..moveTo(-27, -4)
      ..quadraticBezierTo(0, -10, 27, -4)
      ..quadraticBezierTo(19, 5, 0, 5)
      ..quadraticBezierTo(-19, 5, -27, -4)
      ..close();
    canvas.drawPath(
      boat,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xffb38a51).withValues(alpha: opacity),
            const Color(0xff56351f).withValues(alpha: opacity),
          ],
        ).createShader(const Rect.fromLTWH(-27, -8, 54, 13)),
    );
    canvas.drawPath(
      Path()
        ..moveTo(-25, -3)
        ..quadraticBezierTo(0, 3, 25, -3),
      Paint()
        ..color = const Color(0xffefd1a0).withValues(alpha: .65 * opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8,
    );
    final paper = Path()
      ..moveTo(-11, -49)
      ..quadraticBezierTo(0, -53, 11, -49)
      ..cubicTo(20, -43, 24, -24, 17, -9)
      ..quadraticBezierTo(0, -3, -17, -9)
      ..cubicTo(-24, -24, -20, -43, -11, -49)
      ..close();
    canvas.drawPath(
      paper,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Color.lerp(
              const Color(0xff78694f),
              const Color(0xffb97f3e),
              light,
            )!.withValues(alpha: opacity),
            Color.lerp(
              const Color(0xffc0ae86),
              const Color(0xfff6d294),
              light,
            )!.withValues(alpha: opacity),
            Color.lerp(
              const Color(0xffd5c6a3),
              const Color(0xffffe8b2),
              light,
            )!.withValues(alpha: opacity),
            Color.lerp(
              const Color(0xff8c7859),
              const Color(0xffbd8649),
              light,
            )!.withValues(alpha: opacity),
          ],
          stops: [0, .34, .61, 1],
        ).createShader(const Rect.fromLTWH(-22, -52, 44, 47)),
    );
    canvas.save();
    canvas.clipPath(paper);
    final innerLight = const Rect.fromLTWH(-26, -43, 52, 52);
    canvas.drawOval(
      innerLight,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(
              0xfffff1b4,
            ).withValues(alpha: .86 * pose.light * opacity),
            const Color(0x00ffca73),
          ],
        ).createShader(innerLight),
    );
    final rib = Paint()
      ..color = const Color(0xff986231).withValues(alpha: .30 * opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .65;
    for (final x in [-.7, -.35, 0.0, .35, .7]) {
      canvas.drawPath(
        Path()
          ..moveTo(x * 14, -51)
          ..cubicTo(x * 29, -39, x * 28, -22, x * 16, -6),
        rib,
      );
    }
    for (final y in [-42.0, -32.0, -22.0, -12.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(-23, y)
          ..quadraticBezierTo(0, y + 3, 23, y),
        Paint()
          ..color = const Color(0xffffefbd).withValues(alpha: .27 * opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7,
      );
    }
    canvas.restore();
    canvas.drawPath(
      paper,
      Paint()
        ..color = const Color(0xff80552c).withValues(alpha: .55 * opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7,
    );
    canvas.drawOval(
      const Rect.fromLTWH(-11, -52, 22, 5),
      Paint()..color = const Color(0xff76502c).withValues(alpha: opacity),
    );
    canvas.drawOval(
      const Rect.fromLTWH(-10, -51, 20, 3),
      Paint()..color = const Color(0xfff2cc88).withValues(alpha: opacity),
    );
    final sway = still ? 0.0 : math.sin(seconds / 24 * math.pi * 2 * 37) * .6;
    final flame = Path()
      ..moveTo(0, -14)
      ..cubicTo(-6, -17, -2, -22, sway, -27)
      ..cubicTo(1, -22, 6, -18, 0, -14)
      ..close();
    canvas.drawPath(
      flame,
      Paint()
        ..color = const Color(
          0xfffff5ce,
        ).withValues(alpha: pose.light * opacity),
    );
    canvas.restore();
  }

  void _farewellLight(
    Canvas canvas,
    LanternPose pose,
    LanternFinalePose finale,
    double progress,
    double ignitionLight,
  ) {
    final phase = LanternMotion.finaleProgress(progress);
    final opacity = finale.lightOpacity * ignitionLight;
    if (opacity <= 0) return;
    final center =
        pose.contact +
        Offset(math.sin(phase * math.pi) * 3, -26 * pose.scale - finale.lift);
    final halo = Rect.fromCircle(center: center, radius: 15 + 3 * phase);
    canvas.drawOval(
      halo,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xffffc36f).withValues(alpha: .34 * opacity),
            const Color(0x00ffc36f),
          ],
        ).createShader(halo),
    );
    final core = Rect.fromCircle(center: center, radius: 5 * (1 - .40 * phase));
    canvas.drawOval(
      core,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xfffff2c6).withValues(alpha: .95 * opacity),
            const Color(0x00ffca78),
          ],
        ).createShader(core),
    );
    // Keep the small rising light readable against the illustrated shore.
    canvas.drawCircle(
      center,
      2 * (1 - .45 * phase),
      Paint()..color = const Color(0xfffff5ce).withValues(alpha: .9 * opacity),
    );
    // A few faint, one-shot motes follow the departing glow, never the loop.
    for (var i = 0; i < 3; i++) {
      final age = ((phase - i * .12) / (1 - i * .12)).clamp(0.0, 1.0);
      if (age <= 0 || age >= 1) continue;
      final alpha = math.sin(age * math.pi) * opacity * .21;
      final mote =
          center +
          Offset(
            [-7.0, 4.0, 8.0][i] * LanternMotion.smooth(age),
            -[3.0, 7.0, 11.0][i] * age,
          );
      canvas.drawCircle(
        mote,
        [.6, .8, .55][i],
        Paint()..color = const Color(0xffffe9b0).withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(LanternLakePainter oldDelegate) =>
      image != oldDelegate.image ||
      shader != oldDelegate.shader ||
      released != oldDelegate.released ||
      still != oldDelegate.still ||
      journey != oldDelegate.journey ||
      ignition != oldDelegate.ignition ||
      water != oldDelegate.water;
}
