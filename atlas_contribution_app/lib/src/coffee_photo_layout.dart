import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'atlas_design.dart';
import 'atlas_page_layout.dart';
import 'atlas_button_artwork.dart';
import 'atlas_atmosphere.dart';
import 'coffee_controls.dart';
import 'models.dart';
import 'photo_crop.dart';

PhotoCrop coffeeDisplayCrop(ContributionPhoto photo) =>
    photo.regions.every((r) => photo.visibleCrop.containsBox(r.box))
    ? photo.visibleCrop
    : PhotoCrop.full;

/// Photo frame and controls for review and symbol annotation.
class CoffeePhotoLayout extends StatelessWidget {
  const CoffeePhotoLayout({
    required this.photo,
    required this.tools,
    required this.footer,
    this.symbolLabels,
    super.key,
  });
  final Widget photo, tools, footer;
  final Widget? symbolLabels;
  static const toolbarHeight = 80.0;
  static const topicArtworkWidth = 69.0;
  static const topicArtworkHeight = 62.0;

  /// Shared header space keeps preview and annotation photographs identical.
  static ({
    double modeWidth,
    double topicWidth,
    double rowHeight,
    double modeHeight,
    double topicHeight,
    bool wrapped,
    double toolbarHeight,
  })
  annotationHeader(double width) {
    final available = math.max(96.0, width - 32);
    // These PNGs contain their own lettering, just like the unchanged home
    // artwork. Keep their original proportions and use native semantic labels.
    final modeWidth = math.min(128.0, available) / 2;
    final topicWidth = math.min(48.0, (available - 8) / 3);
    final modeHeight = modeWidth * 2 * 59 / 113;
    const topicHeight = topicArtworkHeight;
    final rowHeight = math.max(48.0, math.max(modeHeight, topicHeight));
    // Preserve the approved photo geometry while tightening only the targets.
    final wrapped = modeWidth * 2 + 8 + topicArtworkWidth * 3 + 8 > available;
    return (
      modeWidth: modeWidth,
      topicWidth: topicWidth,
      rowHeight: rowHeight,
      modeHeight: modeHeight,
      topicHeight: topicHeight,
      wrapped: wrapped,
      // Reserve the complete PNG, including its transparent rim and shadow,
      // then a separate gap before the photograph.
      toolbarHeight: 64 + rowHeight * (wrapped ? 2 : 1) + 16,
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: LayoutBuilder(
      builder: (context, box) {
        final large = MediaQuery.textScalerOf(context).scale(14) > 19;
        const radius = BorderRadius.all(Radius.circular(14));
        final frame = AtlasAtmosphereRegion(
          kind: AtlasAtmosphereRegionKind.protected,
          child: Material(
            key: const ValueKey('coffee-photo-frame'),
            color: atlasCard,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: const BorderSide(color: atlasBorder),
            ),
            clipBehavior: Clip.antiAlias,
            child: photo,
          ),
        );
        final bottom = Theme(
          data: Theme.of(context).copyWith(
            filledButtonTheme: FilledButtonThemeData(
              style: Theme.of(context).filledButtonTheme.style?.copyWith(
                minimumSize: WidgetStatePropertyAll(Size(48, large ? 88 : 48)),
              ),
            ),
          ),
          child: footer,
        );
        final height = (box.maxHeight - 192).clamp(96.0, double.infinity);
        final toolsTop = large ? height - 60 : height + 16;
        final footerHeight = large ? 180.0 : 112.0;
        if (symbolLabels != null) {
          // At large text sizes review places its tools over the bottom 68 dp
          // of the frame. Let the controls grow and scroll at their text size.
          final content = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SizedBox(
                      width: double.infinity,
                      height: height,
                      child: frame,
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      large ? 4 : 0,
                      toolsTop,
                      large ? 4 : 0,
                      0,
                    ),
                    child: large
                        ? CoffeeControlSurface(child: tools)
                        : ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 64),
                            child: tools,
                          ),
                  ),
                ],
              ),
              symbolLabels!,
            ],
          );
          if (box.maxHeight < footerHeight + 96) {
            return SingleChildScrollView(
              child: Column(children: [content, bottom]),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  key: const ValueKey('coffee-annotation-actions'),
                  child: content,
                ),
              ),
              SizedBox(height: footerHeight, child: bottom),
            ],
          );
        }
        return Stack(
          children: [
            Positioned(top: 8, left: 0, right: 0, height: height, child: frame),
            Positioned(
              left: large ? 4 : 0,
              right: large ? 4 : 0,
              top: toolsTop,
              height: 64,
              child: large ? CoffeeControlSurface(child: tools) : tools,
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: footerHeight,
              child: bottom,
            ),
          ],
        );
      },
    ),
  );
}

class CoffeeControlSurface extends StatelessWidget {
  const CoffeeControlSurface({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(
    color: atlasCard,
    elevation: 2,
    shadowColor: atlasCoffee.withValues(alpha: .2),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: const BorderSide(color: atlasBorder),
    ),
    child: child,
  );
}

/// A compact visible surface inside an unchanged accessible touch target.
class CoffeeOverlayButton extends StatelessWidget {
  const CoffeeOverlayButton({
    required this.child,
    required this.onPressed,
    required this.tooltip,
    this.selected,
    this.foregroundColor = atlasCoffee,
    super.key,
  });
  final Widget child;
  final VoidCallback? onPressed;
  final String tooltip;
  final bool? selected;
  final Color foregroundColor;
  @override
  Widget build(BuildContext context) => Semantics(
    label: tooltip,
    button: true,
    selected: selected,
    enabled: onPressed != null,
    onTap: onPressed,
    excludeSemantics: true,
    child: Tooltip(
      message: tooltip,
      child: AtlasButtonCaption(
        label: child,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: EdgeInsets.zero,
            foregroundColor: selected == true ? atlasCard : foregroundColor,
            backgroundColor: Colors.transparent,
            side: BorderSide.none,
            textStyle: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: onPressed == null
                  ? Theme.of(context).disabledColor
                  : selected == true
                  ? atlasCard
                  : foregroundColor,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

Widget coffeeActionButton(
  CoffeeAction action,
  TextStyle style, {
  bool above = false,
  double iconSpacing = 4,
  EdgeInsets padding = const EdgeInsets.fromLTRB(12, 10, 12, 16),
  VoidCallback? callback,
}) => Tooltip(
  message: action.tooltip ?? action.label,
  child: TextButton(
    key: action.key,
    onPressed: action.onPressed == null ? null : callback ?? action.onPressed,
    style: TextButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: padding,
      foregroundColor: atlasCoffee,
      backgroundColor: Colors.transparent,
      side: BorderSide.none,
      textStyle: style,
    ),
    child: above && action.icon != null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              action.iconWidget ?? Icon(action.icon, size: 16),
              SizedBox(height: iconSpacing),
              Text(action.label, textAlign: TextAlign.center),
            ],
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (action.icon != null) ...[
                action.iconWidget ?? Icon(action.icon, size: 16),
                const SizedBox(width: 4),
              ],
              Flexible(child: Text(action.label, textAlign: TextAlign.center)),
            ],
          ),
  ),
);

/// Whole buttons, with explicit page controls when a row cannot fit.
class CoffeeActionStrip extends StatefulWidget {
  const CoffeeActionStrip(
    this.actions, {
    this.iconsAbove = false,
    this.prioritizeFirst = false,
    super.key,
  });
  final List<CoffeeAction> actions;
  final bool iconsAbove;
  final bool prioritizeFirst;
  @override
  State<CoffeeActionStrip> createState() => _CoffeeActionStripState();
}

class _CoffeeActionStripState extends State<CoffeeActionStrip> {
  int _page = 0;

  Future<void> _menu(TextStyle style, Iterable<CoffeeAction> actions) {
    var chosen = false;
    return showAtlasBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: atlasCream,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final action in actions)
                coffeeActionButton(
                  action,
                  style,
                  callback: () {
                    if (chosen ||
                        ModalRoute.of(sheetContext)?.isCurrent != true) {
                      return;
                    }
                    chosen = true;
                    Navigator.pop(sheetContext);
                    action.onPressed?.call();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final actions = widget.actions;
      if (actions.isEmpty) return const SizedBox.shrink();
      final style =
          Theme.of(
            context,
          ).textTheme.labelLarge?.merge(CoffeeActions.textStyle) ??
          CoffeeActions.textStyle;
      var captionHeight = 0.0;
      for (final action in actions) {
        final painter = TextPainter(
          text: TextSpan(text: action.label, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        captionHeight = math.max(captionHeight, painter.height);
      }
      final above =
          widget.iconsAbove &&
          (!box.hasBoundedHeight || captionHeight + 46 <= box.maxHeight + .01);
      final widths = actions.map((action) {
        final text = TextPainter(
          text: TextSpan(text: action.label, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        return math.max(
          48.0,
          text.width.ceilToDouble() +
              24 +
              (!above && action.icon != null ? 20 : 0),
        );
      }).toList();
      final widest = widths.reduce(math.max);
      if (widest <= box.maxWidth / actions.length) {
        return Row(
          children: [
            for (final action in actions)
              Expanded(child: coffeeActionButton(action, style, above: above)),
          ],
        );
      }
      final available = box.maxWidth - 96;
      if (widget.prioritizeFirst) {
        return Row(
          children: [
            Expanded(child: coffeeActionButton(actions.first, style)),
            IconButton(
              tooltip: 'Diğer işlemler',
              onPressed: () => _menu(style, actions.skip(1)),
              icon: const Icon(Icons.more_horiz),
            ),
          ],
        );
      }
      if (widest > available) {
        return TextButton.icon(
          key: const ValueKey('coffee-actions-menu'),
          onPressed: () => _menu(style, actions),
          icon: const Icon(Icons.more_horiz, size: 18),
          label: const Text('İşlemler'),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
            textStyle: style,
          ),
        );
      }
      final perPage = math.max(1, (available / widest).floor());
      final pages = (actions.length / perPage).ceil();
      _page = _page.clamp(0, pages - 1);
      final visible = actions.skip(_page * perPage).take(perPage);
      return Semantics(
        label: 'İşlemler ${_page + 1} / $pages',
        child: Row(
          children: [
            SizedBox(
              width: 48,
              child: IconButton(
                key: const ValueKey('coffee-actions-previous'),
                tooltip: 'Önceki işlemler',
                onPressed: _page == 0 ? null : () => setState(() => _page--),
                icon: const Icon(Icons.chevron_left),
              ),
            ),
            for (final action in visible)
              Expanded(child: coffeeActionButton(action, style, above: above)),
            SizedBox(
              width: 48,
              child: IconButton(
                key: const ValueKey('coffee-actions-next'),
                tooltip: 'Sonraki işlemler',
                onPressed: _page + 1 == pages
                    ? null
                    : () => setState(() => _page++),
                icon: const Icon(Icons.chevron_right),
              ),
            ),
          ],
        ),
      );
    },
  );
}
