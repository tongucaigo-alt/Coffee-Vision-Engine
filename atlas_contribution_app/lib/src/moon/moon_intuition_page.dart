import 'umay_moon_guides.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../atlas_design.dart';
import 'intuition_round.dart';

class IntuitionGamePage extends StatefulWidget {
  const IntuitionGamePage({this.newRound, super.key});
  final IntuitionRound Function()? newRound;
  @override
  State<IntuitionGamePage> createState() => _IntuitionGamePageState();
}

class _IntuitionGamePageState extends State<IntuitionGamePage>
    with SingleTickerProviderStateMixin {
  late IntuitionRound _round = _newRound();
  Timer? _revealTimer;
  bool _revealed = false;
  late final _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );

  @override
  void initState() {
    super.initState();
    _glow.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) setState(() {});
    });
  }

  IntuitionRound _newRound() => widget.newRound?.call() ?? IntuitionRound();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      if (_round.selected != null) {
        _revealTimer?.cancel();
        _revealed = true;
      }
      _glow.reset();
    }
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    _glow.dispose();
    super.dispose();
  }

  void _choose(int index) {
    if (!_round.select(index)) return;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    setState(() => _revealed = reducedMotion);
    if (reducedMotion) return;
    // Keep the hidden star entirely out of the artwork and semantics until
    // the wait finishes. The short celebration starts after the full reveal.
    _revealTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _revealed = true);
      if (!MediaQuery.disableAnimationsOf(context)) _glow.forward(from: 0);
    });
  }

  void _replay() {
    _revealTimer?.cancel();
    _glow.reset();
    setState(() {
      _round = _newRound();
      _revealed = false;
    });
  }

  static const _intro = 'Üç taştan birinde yıldız var. İçinden gelen taşı seç.';
  static const _resultStyle = TextStyle(
    fontFamily: 'Literata',
    fontSize: 21,
    color: atlasCoffee,
    height: 1.4,
  );
  double _textHeight(String text, TextStyle style, double width) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: Theme.of(context).textTheme.bodyMedium!.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) {
    final done = _revealed;
    return MoonGuide(
      id: done ? 'moon-intuition-result' : 'moon-intuition',
      ready:
          _round.selected == null ||
          done &&
              (_glow.isCompleted || MediaQuery.disableAnimationsOf(context)),
      child: Scaffold(
        appBar: AppBar(title: const Text('Sezgi Oyunu')),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewport) {
              final width = math.min(480.0, viewport.maxWidth - 40);
              final stoneWidth = math.min(360.0, width);
              final stageHeight = (stoneWidth / 3 - 8) / .88;
              // Reserve the longest result and the action before a stone is
              // chosen, including the user's text size. No hidden control exists.
              final resultHeight =
                  [
                        'Yıldız beliriyor…',
                        'Bu tur yıldızı buldun.',
                        'Yıldız bu kez buradaydı.',
                      ]
                      .map(
                        (text) => _textHeight(text, _resultStyle, width - 36),
                      )
                      .reduce(math.max) +
                  32;
              final buttonStyle = Theme.of(context).filledButtonTheme.style;
              final buttonPadding =
                  buttonStyle?.padding
                      ?.resolve({})
                      ?.resolve(Directionality.of(context)) ??
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 14);
              final buttonWidth = math.min(
                width,
                AtlasPrimaryButton.preferredWidth *
                    (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
                      1,
                      2,
                    ),
              );
              final replayHeight = math.max(
                buttonStyle?.minimumSize?.resolve({})?.height ?? 52,
                _textHeight(
                      'Yeniden oyna',
                      buttonStyle?.textStyle?.resolve({}) ??
                          Theme.of(context).textTheme.labelLarge!,
                      buttonWidth - buttonPadding.horizontal,
                    ) +
                    buttonPadding.vertical,
              );
              return SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 480,
                        minHeight: math.max(0, viewport.maxHeight - 52),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.nightlight_round,
                                size: 32,
                                color: atlasSageInk,
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                _intro,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'Literata',
                                  fontSize: 24,
                                  color: atlasInk,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            key: const ValueKey('moon-intuition-stage'),
                            height: stageHeight,
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 360,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    for (var i = 0; i < 3; i++)
                                      Expanded(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                          ),
                                          child: Semantics(
                                            container: true,
                                            button: true,
                                            label: done && _round.star == i
                                                ? 'Ay taşı ${i + 1}, yıldız burada'
                                                : 'Ay taşı ${i + 1}',
                                            enabled: _round.selected == null,
                                            selected: _round.selected == i,
                                            onTap: _round.selected == null
                                                ? () => _choose(i)
                                                : null,
                                            child: ExcludeSemantics(
                                              child: InkWell(
                                                key: ValueKey('moon-stone-$i'),
                                                onTap: _round.selected == null
                                                    ? () => _choose(i)
                                                    : null,
                                                borderRadius:
                                                    BorderRadius.circular(30),
                                                splashFactory:
                                                    NoSplash.splashFactory,
                                                overlayColor:
                                                    WidgetStateProperty.resolveWith(
                                                      (states) =>
                                                          states.contains(
                                                            WidgetState.focused,
                                                          )
                                                          ? atlasSageSurface
                                                                .withValues(
                                                                  alpha: .4,
                                                                )
                                                          : Colors.transparent,
                                                    ),
                                                child: AspectRatio(
                                                  aspectRatio: .88,
                                                  child: AnimatedBuilder(
                                                    animation: _glow,
                                                    builder: (_, _) => CustomPaint(
                                                      key: ValueKey(
                                                        'moon-stone-art-$i',
                                                      ),
                                                      painter: _MoonStonePainter(
                                                        selected:
                                                            _round.selected ==
                                                            i,
                                                        star:
                                                            done &&
                                                                _round.star == i
                                                            ? 1
                                                            : 0,
                                                        glow:
                                                            done &&
                                                                _round.star == i
                                                            ? math.sin(
                                                                math.pi *
                                                                    _glow.value,
                                                              )
                                                            : 0,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                key: const ValueKey('moon-intuition-result'),
                                width: double.infinity,
                                height: resultHeight,
                                child: _round.selected == null
                                    ? null
                                    : Card(
                                        child: Center(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 18,
                                              vertical: 16,
                                            ),
                                            child: Semantics(
                                              liveRegion: true,
                                              child: Text(
                                                done
                                                    ? _round.selected ==
                                                              _round.star
                                                          ? 'Bu tur yıldızı buldun.'
                                                          : 'Yıldız bu kez buradaydı.'
                                                    : 'Yıldız beliriyor…',
                                                textAlign: TextAlign.center,
                                                style: _resultStyle,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                key: const ValueKey('moon-intuition-replay'),
                                width: double.infinity,
                                height: replayHeight,
                                child: done
                                    ? AtlasPrimaryButton(
                                        key: const ValueKey(
                                          'moon-intuition-replay-action',
                                        ),
                                        onPressed: _replay,
                                        child: const Text('Yeniden oyna'),
                                      )
                                    : null,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MoonStonePainter extends CustomPainter {
  const _MoonStonePainter({
    required this.selected,
    required this.star,
    required this.glow,
  });
  final bool selected;
  final double star;
  final double glow;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      size.width * .10,
      size.height * .10,
      size.width * .80,
      size.height * .73,
    );
    // All three stones share this exact form and grain before the choice.
    final stone = Path()
      ..moveTo(size.width * .49, size.height * .10)
      ..cubicTo(
        size.width * .70,
        size.height * .09,
        size.width * .88,
        size.height * .22,
        size.width * .89,
        size.height * .43,
      )
      ..cubicTo(
        size.width * .91,
        size.height * .65,
        size.width * .77,
        size.height * .81,
        size.width * .55,
        size.height * .83,
      )
      ..cubicTo(
        size.width * .33,
        size.height * .85,
        size.width * .13,
        size.height * .74,
        size.width * .12,
        size.height * .54,
      )
      ..cubicTo(
        size.width * .10,
        size.height * .33,
        size.width * .27,
        size.height * .11,
        size.width * .49,
        size.height * .10,
      )
      ..close();
    final shadow = Rect.fromCenter(
      center: Offset(size.width * .51, size.height * .85),
      width: size.width * .82,
      height: size.height * .12,
    );
    // Stretch the radial falloff with its oval so the shadow stays broad.
    canvas.save();
    canvas.translate(shadow.center.dx, shadow.center.dy);
    canvas.scale(shadow.width / shadow.height, 1);
    final shadowRadius = shadow.height / 2;
    canvas.drawCircle(
      Offset.zero,
      shadowRadius,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                atlasCoffee.withValues(alpha: selected ? .22 : .15),
                atlasCoffee.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(center: Offset.zero, radius: shadowRadius),
            ),
    );
    canvas.restore();
    canvas.drawPath(
      stone.shift(const Offset(0, 2.2)),
      Paint()..color = atlasCopperInk.withValues(alpha: .48),
    );
    canvas.drawPath(
      stone,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xfffffaeb), Color(0xffbdc8b7)],
        ).createShader(rect),
    );
    canvas.save();
    canvas.clipPath(stone);
    // Fine, unchanging mineral lines keep the material quiet and readable.
    for (var i = 0; i < 5; i++) {
      final y = rect.top + rect.height * (.22 + i * .13);
      canvas.drawPath(
        Path()
          ..moveTo(rect.left - 4, y)
          ..cubicTo(
            rect.left + rect.width * .30,
            y - 4 - i,
            rect.left + rect.width * .62,
            y + 7,
            rect.right + 2,
            y + 1,
          ),
        Paint()
          ..color = (i.isEven ? atlasCopper : atlasCard).withValues(
            alpha: i.isEven ? .08 : .17,
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = .65,
      );
    }
    canvas.restore();
    canvas.drawPath(
      stone,
      Paint()
        ..color = selected ? atlasSageInk : atlasCopper.withValues(alpha: .58)
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 2.2 : .85,
    );
    if (star > 0) {
      final path = Path();
      final center = Offset(size.width * .51, size.height * .47);
      for (var i = 0; i < 10; i++) {
        final angle = -math.pi / 2 + i * math.pi / 5;
        final radius = size.width * (i.isEven ? .19 : .081);
        final point =
            center + Offset(math.cos(angle), math.sin(angle)) * radius;
        if (i == 0) {
          path.moveTo(point.dx, point.dy);
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }
      path.close();
      if (glow > 0) {
        final halo = Rect.fromCircle(center: center, radius: size.width * .34);
        canvas.drawOval(
          halo,
          Paint()
            ..shader = RadialGradient(
              colors: [
                atlasCard.withValues(alpha: .64 * glow),
                atlasCard.withValues(alpha: 0),
              ],
            ).createShader(halo),
        );
      }
      canvas.drawPath(
        path,
        Paint()..color = atlasCoffee.withValues(alpha: star),
      );
    }
  }

  @override
  bool shouldRepaint(_MoonStonePainter oldDelegate) =>
      selected != oldDelegate.selected ||
      star != oldDelegate.star ||
      glow != oldDelegate.glow;
}
