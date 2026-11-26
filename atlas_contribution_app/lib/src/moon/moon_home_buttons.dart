import 'dart:math' as math;
import 'dart:ui' show ClipOp;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import '../atlas_palette.dart';

/// Presentation only; routes and availability are supplied by the Moon page.
class MoonHomeAction {
  const MoonHomeAction(
    this.id,
    this.label,
    this.asset,
    this.onPressed, {
    this.locked = false,
  });
  final String id, label, asset;
  final VoidCallback? onPressed;
  final bool locked;
}

/// Balances the constellation slightly below the remaining content's midpoint.
class MoonHomeButtons extends StatelessWidget {
  const MoonHomeButtons({required this.actions, super.key});
  final List<MoonHomeAction> actions;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final width = math.max(0.0, constraints.crossAxisExtent - 48);
      final remaining = math.max(
        0.0,
        constraints.viewportMainAxisExtent - constraints.precedingScrollExtent,
      );
      final bottomPadding = remaining < 220 ? 4.0 : 24.0;
      final available = math.max(0.0, remaining - bottomPadding);
      final layout = _layout(context, width, available);
      return SliverPadding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, bottomPadding),
        sliver: SliverToBoxAdapter(
          child: SizedBox(
            height: math.max(available, layout.height),
            child: Align(
              alignment: const Alignment(0, .30),
              child: SizedBox(
                key: const ValueKey('moon-home-buttons'),
                width: width,
                height: layout.height,
                child: FocusTraversalGroup(
                  policy: OrderedTraversalPolicy(),
                  child: Stack(
                    children: [
                      if (layout.connectStars)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ExcludeSemantics(
                              child: CustomPaint(
                                key: const ValueKey(
                                  'moon-cassiopeia-connections',
                                ),
                                painter: _CassiopeiaConnections(layout),
                              ),
                            ),
                          ),
                        ),
                      for (var i = 0; i < actions.length; i++)
                        Positioned.fromRect(
                          rect: layout.rects[i],
                          child: FocusTraversalOrder(
                            order: NumericFocusOrder(i.toDouble()),
                            child: _MoonButton(
                              action: actions[i],
                              diameter: layout.diameters[i],
                              captionWidth: layout.captionWidths[i],
                              inlineCaption: layout.inlineCaptions[i],
                              style: _style(context, i),
                              order: i,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  TextStyle _style(BuildContext context, int index) =>
      Theme.of(context).textTheme.bodyMedium!.copyWith(
        fontSize: index == 0 ? 14 : 13,
        fontWeight: index == 0
            ? FontWeight.w700
            : index == 1
            ? FontWeight.w600
            : FontWeight.w400,
        color: atlasInk,
        height: 1.35,
      );

  _Constellation _layout(BuildContext context, double width, double height) {
    final unit = (width / 312).clamp(.85, 1.12);
    double textHeight(int index, double maxWidth) {
      final painter = TextPainter(
        text: TextSpan(
          text: actions[index].label,
          style: _style(context, index),
        ),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
      )..layout(maxWidth: maxWidth);
      final result = painter.height.ceilToDouble();
      painter.dispose();
      return result;
    }

    _Constellation cassiopeia(double scale) {
      final diameters = [
        112.0,
        96.0,
        64.0,
        64.0,
        64.0,
      ].map((d) => d * unit * scale).toList();
      final captions = List.generate(
        5,
        (i) => i < 2 ? diameters[i] : 84 * unit,
      );
      final heights = List.generate(
        5,
        (i) => diameters[i] + 6 + textHeight(i, captions[i]),
      );
      final cells = List.generate(
        5,
        (i) => math.max(diameters[i], captions[i]),
      );
      final gap = 12 * unit;
      final stoneTop = diameters[0] * .65;
      final sunTop = diameters[0] * .55;
      final lanternTop = math.max(heights[0], stoneTop + heights[3]) + gap;
      final harmonyTop =
          math.max(sunTop + heights[1], stoneTop + heights[3]) + gap;
      final centers = [
        cells[0] / 2,
        width - cells[1] / 2,
        width * .30,
        width * .50,
        width * .70,
      ];
      final rects = [
        for (var i = 0; i < 5; i++)
          Rect.fromLTWH(
            centers[i] - cells[i] / 2,
            [0.0, sunTop, lanternTop, stoneTop, harmonyTop][i],
            cells[i],
            heights[i],
          ),
      ];
      return _Constellation(
        rects,
        diameters,
        captions,
        rects.map((r) => r.bottom).reduce(math.max),
        connectStars: true,
      );
    }

    var result = cassiopeia(1);
    if (result.height <= height) return result;
    // Reduce only the artwork on shorter displays; never reduce system text.
    final minimumScale = 48 / (64 * unit);
    for (var scale = .96; scale >= minimumScale; scale -= .04) {
      result = cassiopeia(scale);
      if (result.height <= height) return result;
    }

    // Large text / short viewports use compact rows with the same hierarchy.
    // When the untouched heading itself consumes most of the viewport, retain
    // the pre-existing scroll fallback so every full label remains accessible.
    final diameters = [62.0, 54.0, 48.0, 48.0, 48.0];
    final wideCell = (width - 12) / 2;
    final smallCell = (width - 16) / 3;
    final largeText = MediaQuery.textScalerOf(context).scale(13) > 16;
    final cells = [
      wideCell,
      wideCell,
      for (var i = 2; i < 5; i++) largeText ? wideCell : smallCell,
    ];
    if (largeText) {
      final heights = List.generate(
        5,
        (i) => diameters[i] + 6 + textHeight(i, cells[i]),
      );
      final middleTop = math.max(heights[0], heights[1]) + 12;
      final lastTop = middleTop + math.max(heights[2], heights[3]) + 12;
      return _Constellation(
        [
          Rect.fromLTWH(0, 0, wideCell, heights[0]),
          Rect.fromLTWH(width - wideCell, 0, wideCell, heights[1]),
          Rect.fromLTWH(0, middleTop, wideCell, heights[2]),
          Rect.fromLTWH(width - wideCell, middleTop, wideCell, heights[3]),
          Rect.fromLTWH(width - wideCell, lastTop, wideCell, heights[4]),
        ],
        diameters,
        cells,
        lastTop + heights[4],
      );
    }
    // Captions beside the main images save height without altering the header.
    cells[0] = wideCell - diameters[0] - 4;
    cells[1] = wideCell - diameters[1] - 4;
    final heights = List.generate(
      5,
      (i) => i < 2
          ? math.max(diameters[i], textHeight(i, cells[i]))
          : diameters[i] + 6 + textHeight(i, cells[i]),
    );
    final lowerTop = math.max(heights[0], heights[1]) + 4;
    final bottom = lowerTop + heights.sublist(2).reduce(math.max);
    return _Constellation(
      [
        Rect.fromLTWH(0, 0, wideCell, heights[0]),
        Rect.fromLTWH(width - wideCell, 0, wideCell, heights[1]),
        for (var i = 2; i < 5; i++)
          Rect.fromLTWH(
            (i - 2) * (smallCell + 8),
            lowerTop,
            smallCell,
            heights[i],
          ),
      ],
      diameters,
      cells,
      bottom,
      inlineCaptions: const [true, true, false, false, false],
    );
  }
}

class _Constellation {
  const _Constellation(
    this.rects,
    this.diameters,
    this.captionWidths,
    this.height, {
    this.inlineCaptions = const [false, false, false, false, false],
    this.connectStars = false,
  });
  final List<Rect> rects;
  final List<double> diameters, captionWidths;
  final double height;
  final List<bool> inlineCaptions;
  final bool connectStars;
}

/// Four fine segments follow the W; captions and circular faces stay clear.
class _CassiopeiaConnections extends CustomPainter {
  const _CassiopeiaConnections(this.layout);
  final _Constellation layout;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    for (var i = 0; i < layout.rects.length; i++) {
      final rect = layout.rects[i];
      final top = rect.top + layout.diameters[i] + 6;
      canvas.clipRect(
        Rect.fromLTRB(
          rect.center.dx - layout.captionWidths[i] / 2,
          top,
          rect.center.dx + layout.captionWidths[i] / 2,
          rect.bottom,
        ).inflate(3),
        clipOp: ClipOp.difference,
      );
    }
    final paint = Paint()
      ..color = const Color(0xffb47a55).withValues(alpha: .48)
      ..strokeWidth = .8
      ..strokeCap = StrokeCap.round;
    const order = [0, 2, 3, 4, 1];
    Offset center(int i) => Offset(
      layout.rects[i].center.dx,
      layout.rects[i].top + layout.diameters[i] / 2,
    );
    for (var n = 0; n < order.length - 1; n++) {
      final a = order[n], b = order[n + 1];
      final start = center(a), end = center(b);
      final delta = end - start;
      final distance = delta.distance;
      final firstRadius = layout.diameters[a] / 2 + 1;
      final secondRadius = layout.diameters[b] / 2 + 1;
      if (distance <= firstRadius + secondRadius) continue;
      final direction = delta / distance;
      canvas.drawLine(
        start + direction * firstRadius,
        end - direction * secondRadius,
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CassiopeiaConnections oldDelegate) =>
      layout != oldDelegate.layout;
}

class _MoonButton extends StatefulWidget {
  const _MoonButton({
    required this.action,
    required this.diameter,
    required this.captionWidth,
    required this.inlineCaption,
    required this.style,
    required this.order,
  });
  final MoonHomeAction action;
  final double diameter, captionWidth;
  final TextStyle style;
  final int order;
  final bool inlineCaption;
  @override
  State<_MoonButton> createState() => _MoonButtonState();
}

class _MoonButtonState extends State<_MoonButton> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final action = widget.action;
    final enabled = action.onPressed != null;
    final artwork = Image.asset(
      action.asset,
      key: ValueKey('moon-art-${action.id}'),
      width: widget.diameter,
      height: widget.diameter,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      cacheWidth: math.min(
        1254,
        (widget.diameter * math.max(2, MediaQuery.devicePixelRatioOf(context)))
            .ceil(),
      ),
    );
    final image = action.locked
        ? Stack(
            children: [
              artwork,
              Positioned(
                top: 0,
                right: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: atlasCard,
                    shape: BoxShape.circle,
                    border: Border.all(color: atlasCopperInk),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.lock, size: 13, color: atlasCoffee),
                  ),
                ),
              ),
            ],
          )
        : artwork;
    final caption = SizedBox(
      width: widget.captionWidth,
      child: Text(
        action.label,
        textAlign: TextAlign.center,
        style: widget.style,
      ),
    );
    final content = widget.inlineCaption
        ? Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [image, const SizedBox(width: 4), caption],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [image, const SizedBox(height: 6), caption],
          );
    return Semantics(
      key: ValueKey('moon-home-${action.id}'),
      container: true,
      button: true,
      label: action.locked ? '${action.label}, kilitli' : action.label,
      enabled: enabled,
      onTap: action.onPressed,
      sortKey: OrdinalSortKey(widget.order.toDouble()),
      child: ExcludeSemantics(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: action.onPressed,
            onHighlightChanged: (pressed) => setState(() => _pressed = pressed),
            borderRadius: BorderRadius.circular(18),
            splashFactory: NoSplash.splashFactory,
            overlayColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? atlasSageInk.withValues(alpha: .1)
                  : Colors.transparent,
            ),
            child: AnimatedScale(
              scale: _pressed ? .97 : 1,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 100),
              child: Opacity(opacity: enabled ? 1 : .45, child: content),
            ),
          ),
        ),
      ),
    );
  }
}
