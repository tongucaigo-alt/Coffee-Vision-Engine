import 'atlas_page_layout.dart';
import 'atlas_button_artwork.dart';
import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:uuid/uuid.dart';
import 'models.dart';
import 'label_picker.dart';
import 'photo_crop.dart';
import 'cropped_photo.dart';
import 'theme.dart';
import 'opencv_traces.dart';
import 'trace_overlay.dart';
import 'atlas_design.dart';
import 'atlas_atmosphere.dart';
import 'coffee_controls.dart';
import 'coffee_photo_layout.dart';

class AnnotationPage extends StatefulWidget {
  const AnnotationPage({
    required this.photo,
    required this.image,
    required this.onSave,
    this.displayCrop,
    this.traces,
    this.modern = false,
    this.navigation,
    this.onComplete,
    this.onFinish,
    this.onSaveOnly,
    this.onSkip,
    this.completionLabel = 'Fotoğrafı tamamla',
    this.selectedFocus,
    this.onFocusChanged,
    this.focusBusy = false,
    super.key,
  });
  final ContributionPhoto photo;
  final ImageProvider image;
  final PhotoCrop? displayCrop;
  final TraceSet? traces;
  final bool modern;
  final Widget? navigation;
  final VoidCallback? onComplete, onFinish, onSaveOnly, onSkip;
  final String completionLabel;
  // The owner persists this preference separately from photo records.
  final String? selectedFocus;
  final ValueChanged<String?>? onFocusChanged;
  final bool focusBusy;
  final Future<void> Function(ContributionPhoto) onSave;
  @override
  State<AnnotationPage> createState() => _AnnotationPageState();
}

class _AnnotationPageState extends State<AnnotationPage> {
  final _lastSymbolKey = GlobalKey();
  final _frameKey = GlobalKey();
  Timer? _markHintTimer;
  bool _showMarkHint = false;

  late ContributionPhoto _photo = widget.photo;
  // Keep the view stable while editing. Existing annotations outside a crop
  // require the full image; they must not disappear or be clipped on save.
  late final PhotoCrop _displayCrop =
      widget.displayCrop != null &&
          widget.photo.regions.every(
            (region) => widget.displayCrop!.containsBox(region.box),
          )
      ? widget.displayCrop!
      : PhotoCrop.full;
  RegionBox? _box;
  String? _editingId;
  bool _saving = false;
  String? _localFocus;
  bool _highlight = false;
  Timer? _highlightTimer;
  late bool _markMode = widget.modern;
  Size _viewport = Size.zero;
  final _transform = TransformationController();
  final _pointers = <int, Offset>{};
  RegionBox? _beforeBox;
  String? _beforeEditingId;
  Offset _downPoint = Offset.zero;
  Size _gestureSize = Size.zero;
  int _action = -3; // -3 photo, -2 empty tap, -1 move, 0..3 resize.
  bool _multi = false, _blocked = false;
  double _pinchDistance = 1, _pinchScale = 1;
  Offset _pinchScene = Offset.zero;

  Rect _boxRect(RegionBox b, Size size) => Rect.fromLTWH(
    b.x * size.width,
    b.y * size.height,
    b.width * size.width,
    b.height * size.height,
  );

  Rect _cornerRect(RegionBox b, int corner, Size size) => Rect.fromLTWH(
    ((corner.isEven ? b.x : b.x + b.width) * size.width - 24).clamp(
      0,
      math.max(0, size.width - 48),
    ),
    ((corner < 2 ? b.y : b.y + b.height) * size.height - 24).clamp(
      0,
      math.max(0, size.height - 48),
    ),
    48,
    48,
  );

  void _setView(double scale, Offset translation) {
    _transform.value = Matrix4.diagonal3Values(scale, scale, 1)
      ..setTranslationRaw(
        translation.dx.clamp(_viewport.width * (1 - scale), 0.0),
        translation.dy.clamp(_viewport.height * (1 - scale), 0.0),
        0,
      );
  }

  void _rebasePinch() {
    final pair = _pointers.values.take(2).toList();
    final midpoint = (pair[0] + pair[1]) / 2;
    _pinchDistance = math.max((pair[1] - pair[0]).distance, .001);
    _pinchScale = _transform.value.getMaxScaleOnAxis();
    _pinchScene = _transform.toScene(midpoint);
  }

  void _abortGesture() {
    if (_pointers.isEmpty) return;
    _box = _beforeBox;
    _editingId = _beforeEditingId;
    _blocked = true;
  }

  void _clearSelection() {
    _highlightTimer?.cancel();
    _highlight = false;
    _editingId = null;
    _box = null;
  }

  void _pointerDown(PointerDownEvent event) {
    if (_saving || _viewport.isEmpty) return;
    setState(() {
      _showMarkHint = false;
      if (_pointers.isEmpty) {
        _beforeBox = _box;
        _beforeEditingId = _editingId;
        _downPoint = event.localPosition;
        _gestureSize = _viewport;
        _multi = false;
        _blocked = false;
        _action = _markMode ? -2 : -3;
      }
      _pointers[event.pointer] = event.localPosition;
      if (_blocked) return;
      if (_pointers.length >= 2) {
        // Undo tentative single-finger edits before giving the gesture to the image.
        _multi = true;
        _box = _beforeBox;
        _editingId = _beforeEditingId;
        _rebasePinch();
        return;
      }
      if (!_markMode) return;
      final scene = _transform.toScene(event.localPosition);
      if (_box case final b?) {
        final rect = _boxRect(b, _viewport);
        final moveCenter = Rect.fromCenter(
          center: rect.center,
          width: rect.width / 3,
          height: rect.height / 3,
        );
        // Small regions have overlapping corner targets; keep their center movable.
        if (moveCenter.contains(scene)) {
          _action = -1;
          return;
        }
        int? nearestCorner;
        var nearestDistance = double.infinity;
        for (var i = 0; i < 4; i++) {
          if (_cornerRect(b, i, _viewport).contains(scene)) {
            final corner = Offset(
              i.isEven ? rect.left : rect.right,
              i < 2 ? rect.top : rect.bottom,
            );
            final distance = (scene - corner).distanceSquared;
            // Equal distances keep the first corner in the stable 0..3 order.
            if (distance < nearestDistance) {
              nearestCorner = i;
              nearestDistance = distance;
            }
          }
        }
        if (nearestCorner != null) {
          _action = nearestCorner;
          return;
        }
        if (rect.contains(scene)) {
          _action = -1;
          return;
        }
      }
      for (final region in _photo.regions.reversed) {
        final displayBox = _displayCrop.toDisplayBox(region.box);
        if (_boxRect(displayBox, _viewport).contains(scene)) {
          _box = displayBox;
          _editingId = region.id;
          _action = -1;
          return;
        }
      }
    });
  }

  void _pointerMove(PointerMoveEvent event) {
    final previous = _pointers[event.pointer];
    if (previous == null) return;
    _pointers[event.pointer] = event.localPosition;
    if (_saving || _blocked) return;
    if (_gestureSize != _viewport) {
      setState(_abortGesture);
      return;
    }
    if (_pointers.length >= 2) {
      final pair = _pointers.values.take(2).toList();
      final midpoint = (pair[0] + pair[1]) / 2;
      final scale =
          (_pinchScale * (pair[1] - pair[0]).distance / _pinchDistance).clamp(
            1.0,
            4.0,
          );
      _setView(scale, midpoint - _pinchScene * scale);
    } else if (!_multi) {
      final delta = event.localPosition - previous;
      if (_action == -3) {
        final value = _transform.value;
        _setView(
          value.getMaxScaleOnAxis(),
          Offset(value.entry(0, 3), value.entry(1, 3)) + delta,
        );
      } else {
        final sceneDelta =
            _transform.toScene(event.localPosition) -
            _transform.toScene(previous);
        if (_action == -1 && _box != null) {
          setState(
            () => _box = _box!.move(
              sceneDelta.dx / _viewport.width,
              sceneDelta.dy / _viewport.height,
            ),
          );
        } else if (_action >= 0 && _box != null) {
          _resize(_action, sceneDelta, _viewport);
        }
      }
    }
  }

  void _pointerEnd(PointerEvent event, {bool cancelled = false}) {
    if (!_pointers.containsKey(event.pointer)) return;
    var choose = false, saveMove = false;
    setState(() {
      if (cancelled) _abortGesture();
      if (!cancelled &&
          !_blocked &&
          !_multi &&
          _markMode &&
          _action == -2 &&
          (event.localPosition - _downPoint).distance <= kTouchSlop) {
        if (_photo.regions.length >= maxRegions) {
          showNotice(
            context,
            'Bu fotoğrafta 10 işaret var. Birini düzenleyebilirsin.',
          );
        } else {
          final scene = _transform.toScene(event.localPosition);
          _editingId = null;
          choose = widget.modern;
          _box = RegionBox(
            (scene.dx / _viewport.width - .075).clamp(0, .85),
            (scene.dy / _viewport.height - .075).clamp(0, .85),
            .15,
            .15,
          );
        }
      }
      if (widget.modern &&
          !cancelled &&
          !_blocked &&
          !_multi &&
          _editingId != null &&
          _box != null) {
        final moved = (event.localPosition - _downPoint).distance > kTouchSlop;
        saveMove = moved && (_action == -1 || _action >= 0);
        if (!moved &&
            _markMode &&
            _action == -1 &&
            _editingId == _beforeEditingId) {
          _clearSelection();
        }
      }
      _pointers.remove(event.pointer);
      if (_pointers.length >= 2 && !_blocked) _rebasePinch();
      // After a pinch, the remaining finger is inert until every finger lifts.
      if (_pointers.isEmpty) {
        _multi = false;
        _blocked = false;
      }
    });
    if (choose) _choose();
    if (saveMove) {
      final regions = _photo.regions
          .map(
            (r) => r.id == _editingId
                ? RegionAnnotation(
                    id: r.id,
                    box: _displayCrop.toFullBox(_box!),
                    label: r.label,
                  )
                : r,
          )
          .toList();
      _persist(_photo.annotated(regions, PhotoDecision.marked));
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _markHintTimer?.cancel();
    _transform.dispose();
    super.dispose();
  }

  Future<bool> _persist(ContributionPhoto next) async {
    setState(() => _saving = true);
    try {
      await widget.onSave(next);
      if (mounted) {
        setState(() {
          _photo = next;
          _box = null;
          _editingId = null;
        });
      }
      return true;
    } catch (_) {
      if (mounted) showNotice(context, 'İşaret kaydedilemedi. Tekrar dene.');
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _choose() async {
    if (_box == null || _saving) return;
    final label = await pickContributionLabel(context);
    if (label == null || !mounted) return;
    final regions = _photo.regions.where((r) => r.id != _editingId).toList();
    if (regions.length >= maxRegions) return;
    regions.add(
      RegionAnnotation(
        id: _editingId ?? const Uuid().v4(),
        box: _displayCrop.toFullBox(_box!),
        label: label == 'uncertain' ? null : label,
      ),
    );
    final saved = await _persist(
      _photo.annotated(regions, PhotoDecision.marked),
    );
    if (saved && mounted && widget.modern && regions.length > 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _lastSymbolKey.currentContext;
        if (mounted && target != null) {
          Scrollable.ensureVisible(
            target,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          );
        }
      });
    }
  }

  Future<void> _decision(PhotoDecision decision) async {
    if (_photo.regions.isNotEmpty) return;
    if (await _persist(_photo.annotated([], decision)) && mounted) {
      _complete();
    }
  }

  void _complete() {
    if (widget.onComplete != null) {
      widget.onComplete!();
    } else {
      Navigator.pop(context);
    }
  }

  void _zoom(double factor) {
    setState(_abortGesture);
    final oldScale = _transform.value.getMaxScaleOnAxis();
    final scale = (oldScale * factor).clamp(1.0, 4.0);
    final center = _viewport.center(Offset.zero);
    final scene = _transform.toScene(center);
    final x = (center.dx - scene.dx * scale).clamp(
      _viewport.width * (1 - scale),
      0.0,
    );
    final y = (center.dy - scene.dy * scale).clamp(
      _viewport.height * (1 - scale),
      0.0,
    );
    _transform.value = Matrix4.diagonal3Values(scale, scale, 1)
      ..setTranslationRaw(x, y, 0);
  }

  void _resize(int corner, Offset delta, Size size) {
    final b = _box!;
    final dx = delta.dx / size.width, dy = delta.dy / size.height;
    var left = b.x, top = b.y, right = b.x + b.width, bottom = b.y + b.height;
    if (corner == 0 || corner == 2) {
      left = (left + dx).clamp(0, right - .025);
    } else {
      right = (right + dx).clamp(left + .025, 1);
    }
    if (corner < 2) {
      top = (top + dy).clamp(0, bottom - .025);
    } else {
      bottom = (bottom + dy).clamp(top + .025, 1);
    }
    setState(() => _box = RegionBox(left, top, right - left, bottom - top));
  }

  Widget _canvas() => LayoutBuilder(
    builder: (context, constraints) {
      final ratio = _displayCrop.aspectRatio(_photo.width, _photo.height);
      final height = widget.modern
          ? constraints.maxHeight
          : math.min(440.0, constraints.maxHeight);
      final width = math.min(constraints.maxWidth, height * ratio);
      final size = Size(width, width / ratio);
      _viewport = size;
      return Center(
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: RawGestureDetector(
            key: const ValueKey('annotation-viewport'),
            behavior: HitTestBehavior.opaque,
            gestures: {
              EagerGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                    EagerGestureRecognizer.new,
                    (_) {},
                  ),
            },
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _pointerDown,
              onPointerMove: _pointerMove,
              onPointerUp: _pointerEnd,
              onPointerCancel: (event) => _pointerEnd(event, cancelled: true),
              child: ClipRect(
                child: InteractiveViewer(
                  transformationController: _transform,
                  minScale: 1,
                  maxScale: 4,
                  panEnabled: false,
                  scaleEnabled: false,
                  child: SizedBox(
                    key: const ValueKey('annotation-canvas'),
                    width: size.width,
                    height: size.height,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CroppedPhoto(
                          image: widget.image,
                          crop: _displayCrop,
                          photoWidth: _photo.width,
                          photoHeight: _photo.height,
                          semanticLabel: _photo.title,
                        ),
                        if (widget.traces case final traces?)
                          TraceOverlay(
                            set: traces,
                            photo: _photo,
                            crop: _displayCrop,
                          ),
                        for (final region in _photo.regions)
                          if (region.id != _editingId)
                            Positioned.fromRect(
                              rect: _boxRect(
                                _displayCrop.toDisplayBox(region.box),
                                size,
                              ),
                              child: Semantics(
                                label: region.title,
                                child: Container(
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: widget.modern
                                          ? const Color(0xff8ec89c)
                                          : Colors.tealAccent,
                                      width: 2,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        if (_box case final b?) ...[
                          Positioned.fromRect(
                            rect: _boxRect(b, size),
                            child: Container(
                              key: const ValueKey('selected-region'),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: widget.modern
                                      ? const Color(0xffffd18a)
                                      : Colors.amberAccent,
                                  width: _highlight ? 5 : 3,
                                ),
                              ),
                            ),
                          ),
                          if (_markMode)
                            for (var i = 0; i < 4; i++)
                              Positioned.fromRect(
                                rect: _cornerRect(b, i, size),
                                child: Semantics(
                                  label: 'Çerçeve köşesi ${i + 1}',
                                  child: SizedBox(
                                    key: ValueKey('resize-corner-$i'),
                                    width: 48,
                                    height: 48,
                                    child: Center(
                                      child: Container(
                                        width: 14,
                                        height: 14,
                                        decoration: BoxDecoration(
                                          color: widget.modern
                                              ? const Color(0xffffd18a)
                                              : Colors.amberAccent,
                                          borderRadius: BorderRadius.circular(
                                            3,
                                          ),
                                          border: Border.all(
                                            color: Colors.black,
                                            width: 2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  Widget _selectedName(RegionAnnotation region, BoxConstraints constraints) =>
      ValueListenableBuilder<Matrix4>(
        valueListenable: _transform,
        builder: (context, matrix, _) {
          final ratio = _displayCrop.aspectRatio(_photo.width, _photo.height);
          final width = math.min(
            constraints.maxWidth,
            constraints.maxHeight * ratio,
          );
          final size = Size(width, width / ratio);
          final origin = Offset(
            (constraints.maxWidth - width) / 2,
            (constraints.maxHeight - size.height) / 2,
          );
          final visible = Rect.fromLTWH(
            origin.dx,
            origin.dy,
            size.width,
            size.height,
          ).deflate(2);
          final style = DefaultTextStyle.of(context).style.merge(
            const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 14,
              height: 1.3,
              color: atlasCoffee,
              fontWeight: FontWeight.w700,
            ),
          );
          final text = TextPainter(
            text: TextSpan(text: region.title, style: style),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout(maxWidth: math.max(1, visible.width - 16));
          final labelSize = Size(
            math.min(visible.width, text.width.ceilToDouble() + 14),
            text.height.ceilToDouble() + 8,
          );
          final box = _box ?? _displayCrop.toDisplayBox(region.box);
          final transformed = MatrixUtils.transformRect(
            matrix,
            _boxRect(box, size),
          ).shift(origin);
          final bottomControlY =
              constraints.maxHeight -
              (MediaQuery.textScalerOf(context).scale(14) > 19 ? 128 : 56);
          final obstacles = <Rect>[
            Rect.fromLTWH(constraints.maxWidth - 56, bottomControlY, 48, 48),
            if (widget.navigation != null) ...[
              Rect.fromLTWH(0, constraints.maxHeight / 2 - 24, 48, 48),
              Rect.fromLTWH(
                constraints.maxWidth - 48,
                constraints.maxHeight / 2 - 24,
                48,
                48,
              ),
              Rect.fromLTWH(56, bottomControlY, constraints.maxWidth - 112, 48),
            ],
            for (var i = 0; i < 4; i++)
              MatrixUtils.transformRect(
                matrix,
                _cornerRect(box, i, size),
              ).shift(origin),
          ];
          Rect candidate(Offset at) => Rect.fromLTWH(
            at.dx.clamp(
              visible.left,
              math.max(visible.left, visible.right - labelSize.width),
            ),
            at.dy.clamp(
              visible.top,
              math.max(visible.top, visible.bottom - labelSize.height),
            ),
            labelSize.width,
            labelSize.height,
          );
          final candidates = <Rect>[
            candidate(
              Offset(transformed.left, transformed.top - labelSize.height - 26),
            ),
            candidate(Offset(transformed.left, transformed.bottom + 26)),
            candidate(Offset(transformed.right + 26, transformed.center.dy)),
            candidate(
              Offset(
                transformed.left - labelSize.width - 26,
                transformed.center.dy,
              ),
            ),
            for (var row = 0; row < 6; row++)
              for (var col = 0; col < 4; col++)
                candidate(
                  Offset(
                    visible.left +
                        col * math.max(0, width - labelSize.width) / 3,
                    visible.top +
                        row * math.max(0, size.height - labelSize.height) / 5,
                  ),
                ),
          ];
          double overlap(Rect rect) => obstacles.fold(0.0, (sum, obstacle) {
            final intersection = rect.intersect(obstacle);
            return sum +
                (intersection.isEmpty
                    ? 0
                    : intersection.width * intersection.height);
          });
          var best = candidates.first;
          for (final rect in candidates) {
            if (overlap(rect) < overlap(best)) best = rect;
            if (overlap(best) == 0) break;
          }
          return Positioned.fromRect(
            rect: best,
            child: IgnorePointer(
              child: Container(
                key: const ValueKey('coffee-selected-name'),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: atlasCream,
                  border: Border.all(color: atlasSage),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(region.title, style: style),
              ),
            ),
          );
        },
      );

  Future<void> _remove(RegionAnnotation region) async {
    final remaining = _photo.regions.where((r) => r.id != region.id).toList();
    await _persist(
      _photo.annotated(
        remaining,
        remaining.isEmpty ? PhotoDecision.unreviewed : PhotoDecision.marked,
      ),
    );
  }

  ({
    double modeWidth,
    double topicWidth,
    double rowHeight,
    double modeHeight,
    double topicHeight,
    bool wrapped,
    double toolbarHeight,
  })
  _headerSize(BuildContext context, double width) {
    return CoffeePhotoLayout.annotationHeader(width);
  }

  Widget _headerArtwork(String name, double width, double height) => Opacity(
    opacity: _saving || widget.focusBusy ? .45 : 1,
    child: SizedBox(
      width: width,
      height: height,
      child: Image.asset(
        'assets/tuslar/3.0x/$name.png',
        key: ValueKey('atlas-art:assets/tuslar/$name.png'),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        excludeFromSemantics: true,
        gaplessPlayback: true,
      ),
    ),
  );

  ButtonStyle get _headerButtonStyle => TextButton.styleFrom(
    padding: EdgeInsets.zero,
    minimumSize: const Size(48, 48),
    backgroundColor: Colors.transparent,
    foregroundColor: atlasCoffee,
    shadowColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    overlayColor: Colors.transparent,
    side: BorderSide.none,
  );

  Widget _focusChoices(
    BuildContext context,
    double width,
    double rowHeight,
    double faceHeight,
  ) {
    const labels = ['Aşk', 'İş', 'Para'];
    const names = ['ask', 'is', 'para'];
    final selected = widget.onFocusChanged == null
        ? _localFocus
        : widget.selectedFocus;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          SizedBox(
            width: width,
            height: rowHeight,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                IgnorePointer(
                  child: OverflowBox(
                    minWidth: CoffeePhotoLayout.topicArtworkWidth,
                    maxWidth: CoffeePhotoLayout.topicArtworkWidth,
                    minHeight: faceHeight,
                    maxHeight: faceHeight,
                    child: SizedBox(
                      key: ValueKey('coffee-focus-surface-${labels[i]}'),
                      child: _headerArtwork(
                        'kategori_${names[i]}${selected == labels[i] ? '_secili' : ''}',
                        CoffeePhotoLayout.topicArtworkWidth,
                        faceHeight,
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Semantics(
                    selected: selected == labels[i],
                    child: TextButton(
                      key: ValueKey('coffee-focus-${labels[i]}'),
                      style: _headerButtonStyle,
                      onPressed: _saving || widget.focusBusy
                          ? null
                          : () {
                              final next = selected == labels[i]
                                  ? null
                                  : labels[i];
                              if (widget.onFocusChanged case final changed?) {
                                changed(next);
                              } else {
                                setState(() => _localFocus = next);
                              }
                            },
                      child: Opacity(
                        opacity: 0,
                        alwaysIncludeSemantics: true,
                        child: Text(
                          labels[i],
                          textScaler: TextScaler.noScaling,
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 10,
                            height: 1.1,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _modeHeader() => LayoutBuilder(
    builder: (context, box) {
      final layout = _headerSize(context, box.maxWidth);
      return SafeArea(
        bottom: false,
        child: AtlasOriginalButtons(
          child: Stack(
            children: [
              Positioned(
                right: 16,
                top: 64 + (layout.wrapped ? layout.rowHeight : 0),
                height: layout.rowHeight,
                child: _focusChoices(
                  context,
                  layout.topicWidth,
                  layout.rowHeight,
                  layout.topicHeight,
                ),
              ),
              Positioned(
                left: 16,
                top: 64,
                width: layout.modeWidth * 2,
                height: layout.rowHeight,
                child: Stack(
                  key: const ValueKey('coffee-mode-control'),
                  alignment: Alignment.center,
                  children: [
                    IgnorePointer(
                      child: _headerArtwork(
                        _markMode ? 'isaret_secili' : 'tasi_secili',
                        layout.modeWidth * 2,
                        layout.modeHeight,
                      ),
                    ),
                    Positioned.fill(
                      child: Row(
                        children: [
                          for (final mode in [false, true])
                            Expanded(
                              child: Semantics(
                                label: mode ? 'İşaret' : 'Taşı',
                                button: true,
                                selected: _markMode == mode,
                                enabled: !_saving,
                                onTap: _saving ? null : () => _selectMode(mode),
                                excludeSemantics: true,
                                child: Tooltip(
                                  message: mode ? 'İşaret' : 'Taşı',
                                  child: SizedBox.expand(
                                    child: TextButton(
                                      key: ValueKey('coffee-mode-button-$mode'),
                                      onPressed: _saving
                                          ? null
                                          : () => _selectMode(mode),
                                      style: _headerButtonStyle,
                                      child: Opacity(
                                        opacity: 0,
                                        alwaysIncludeSemantics: true,
                                        child: Text(
                                          mode ? 'İşaret' : 'Taşı',
                                          textScaler: TextScaler.noScaling,
                                          key: ValueKey(
                                            'coffee-mode-surface-$mode',
                                          ),
                                          style: const TextStyle(
                                            fontFamily: 'Plus Jakarta Sans',
                                            fontSize: 12,
                                            height: 1.1,
                                            fontWeight: FontWeight.w600,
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
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  void _showPhoto() {
    final frame = _frameKey.currentContext;
    if (frame != null) {
      final scroll = Scrollable.of(frame).position;
      scroll.jumpTo(scroll.minScrollExtent);
    }
  }

  void _selectMode(bool mode, {bool showHint = false}) {
    _markHintTimer?.cancel();
    setState(() {
      _abortGesture();
      _markMode = mode;
      _showMarkHint = showHint;
    });
    if (showHint) {
      _showPhoto();
      _markHintTimer = Timer(const Duration(seconds: 3), () {
        setState(() => _showMarkHint = false);
      });
    }
  }

  Widget _symbolChip(RegionAnnotation region) => atlasChoiceChip(
    key: ValueKey('coffee-region-${region.id}'),
    showCheckmark: false,
    avatar: LabelIcon(region.label, size: 20),
    label: Text(region.title),
    selected: _editingId == region.id,
    onSelected: _saving
        ? null
        : (isSelected) => setState(() {
            _abortGesture();
            if (!isSelected) {
              _clearSelection();
              return;
            }
            _showPhoto();
            _editingId = region.id;
            _box = _displayCrop.toDisplayBox(region.box);
            _markMode = true;
            _highlight = true;
            _highlightTimer?.cancel();
            _highlightTimer = Timer(const Duration(milliseconds: 350), () {
              if (mounted) {
                setState(() => _highlight = false);
              }
            });
          }),
  );

  Widget _modernBody() {
    final selected = _photo.regions
        .where((r) => r.id == _editingId)
        .firstOrNull;
    final large = MediaQuery.textScalerOf(context).scale(14) > 19;
    final actionStyle =
        Theme.of(
          context,
        ).textTheme.labelLarge?.merge(CoffeeActions.textStyle) ??
        CoffeeActions.textStyle;
    final photoActions = [
      if (selected == null)
        CoffeeAction(
          'Sembol işaretle',
          _saving ? null : () => _selectMode(true, showHint: true),
          icon: LucideIcons.scan,
          key: const ValueKey('coffee-symbol-seen'),
        )
      else ...[
        CoffeeAction(
          'Değiştir',
          _saving ? null : _choose,
          icon: Icons.refresh,
          key: const ValueKey('coffee-change-region'),
        ),
        CoffeeAction(
          'Kaldır',
          _saving ? null : () => _remove(selected),
          icon: Icons.remove_circle_outline,
          key: const ValueKey('coffee-remove-region'),
        ),
      ],
      if (_photo.regions.isEmpty)
        CoffeeAction(
          'Bu fotoğrafı geç',
          _saving ? null : () => _decision(PhotoDecision.skipped),
          icon: Icons.skip_next_outlined,
          key: const ValueKey('coffee-skip-photo'),
        ),
    ];
    final pendingSelection = _box != null && _editingId == null;
    return CoffeePhotoLayout(
      key: const ValueKey('coffee-annotation-body'),
      photo: LayoutBuilder(
        key: _frameKey,
        builder: (context, box) => Stack(
          fit: StackFit.expand,
          children: [
            _canvas(),
            if (selected != null) _selectedName(selected, box),
            if (widget.navigation != null)
              Positioned.fill(child: widget.navigation!),
            Positioned(
              right: 8,
              bottom: large ? 80 : 8,
              child: CoffeeOverlayButton(
                key: const ValueKey('coffee-zoom-control'),
                tooltip: 'Fotoğrafı sığdır',
                onPressed: _saving
                    ? null
                    : () {
                        setState(_abortGesture);
                        _transform.value = Matrix4.identity();
                      },
                child: const Icon(LucideIcons.maximize, size: 16),
              ),
            ),
            if (_showMarkHint)
              Positioned(
                top: 6,
                left: 8,
                right: 8,
                child: IgnorePointer(
                  child: Center(
                    child: Semantics(
                      liveRegion: true,
                      child: Material(
                        color: atlasCard,
                        borderRadius: BorderRadius.circular(8),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Text(
                            'Fotoğrafta gördüğün şeklin üzerine dokun.',
                            style: CoffeeActions.textStyle,
                            textAlign: TextAlign.center,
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
      tools: LayoutBuilder(
        builder: (context, box) {
          final regions = _photo.regions;
          const columns = 5;
          final cell = regions.isEmpty ? 4.0 : 16.0;
          final gap = regions.isEmpty ? 3.0 : 4.0;
          final gridWidth = columns * cell + (columns - 1) * gap;
          final buttonWidth = math.min(
            large ? 220.0 : 160.0,
            (box.maxWidth - gridWidth - 4) / photoActions.length,
          );
          return Row(
            children: [
              for (final action in photoActions)
                SizedBox(
                  width: buttonWidth,
                  child: coffeeActionButton(
                    action,
                    actionStyle.copyWith(height: 1.15),
                    above: true,
                    iconSpacing: 2,
                    padding: const EdgeInsets.fromLTRB(14, 13, 14, 19),
                  ),
                ),
              const Spacer(),
              Semantics(
                key: const ValueKey('coffee-symbol-summary'),
                label: regions.isEmpty
                    ? 'Henüz sembol işaretlenmedi'
                    : '${regions.length} sembol: ${regions.map((r) => r.title).join(', ')}',
                excludeSemantics: true,
                child: SizedBox(
                  width: gridWidth,
                  child: Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (var i = 0; i < maxRegions; i++)
                        SizedBox.square(
                          dimension: cell,
                          child: i < regions.length
                              ? LabelIcon(regions[i].label, size: cell)
                              : Center(
                                  child: Container(
                                    key: ValueKey('coffee-empty-symbol-$i'),
                                    width: 3.5,
                                    height: 3.5,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: atlasCoffee.withValues(alpha: .30),
                                    ),
                                  ),
                                ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
      symbolLabels: _photo.regions.isEmpty
          ? const SizedBox.shrink()
          : Wrap(
              key: const ValueKey('coffee-selected-symbols'),
              spacing: 4,
              runSpacing: 2,
              children: [
                for (final region in _photo.regions)
                  if (region == _photo.regions.last)
                    KeyedSubtree(
                      key: _lastSymbolKey,
                      child: _symbolChip(region),
                    )
                  else
                    _symbolChip(region),
              ],
            ),
      footer: Padding(
        padding: EdgeInsets.symmetric(
          vertical: pendingSelection
              ? 5
              : large
              ? 8
              : 4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pendingSelection)
              Center(
                child: SizedBox(
                  width: 200,
                  height: large ? 88 : 54,
                  child: AtlasOriginalButtons(
                    child: TextButton(
                      key: const ValueKey('coffee-choose-area'),
                      onPressed: _saving ? null : _choose,
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(48, 48),
                        backgroundColor: Colors.transparent,
                        foregroundColor: atlasCoffee,
                        side: BorderSide.none,
                        overlayColor: Colors.transparent,
                      ),
                      child: const AtlasSelectionFace(
                        selected: false,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.scan, size: 16),
                              SizedBox(width: 6),
                              Text(
                                'Bu alanı seç',
                                style: TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 13,
                                  height: 1.1,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              )
            else
              AtlasPrimaryButton.icon(
                key: const ValueKey('coffee-create-fortune'),
                buttonKey: const ValueKey('coffee-create-fortune-face'),
                style: FilledButton.styleFrom(
                  disabledForegroundColor: const Color(0xff251b14),
                ),
                onPressed: _saving ? null : widget.onFinish,
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: const Text('Falımı Oluştur'),
              ),
            CoffeeActionStrip([
              CoffeeAction(
                'Yalnız Kaydet',
                _saving ? null : widget.onSaveOnly,
                key: const ValueKey('coffee-save-only'),
              ),
              CoffeeAction(
                'Kalanları geç',
                _saving ? null : widget.onSkip,
                key: const ValueKey('coffee-skip-remaining'),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AtlasAtmosphereSurface(
    scene: widget.modern ? AtlasAtmosphereScene.coffeePhoto : null,
    child: atlasScaffold(
      appBar: AppBar(
        leading: widget.modern
            ? const Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: SizedBox(height: 48, child: BackButton()),
                ),
              )
            : null,
        toolbarHeight: widget.modern
            ? _headerSize(
                context,
                MediaQuery.sizeOf(context).width,
              ).toolbarHeight
            : null,
        flexibleSpace: widget.modern ? _modeHeader() : null,
        title: Padding(
          padding: EdgeInsets.only(
            bottom: widget.modern
                ? _headerSize(
                        context,
                        MediaQuery.sizeOf(context).width,
                      ).toolbarHeight -
                      80
                : 0,
          ),
          child: Text(
            widget.modern ? 'Sen ne görüyorsun?' : _photo.title,
            style: widget.modern
                ? const TextStyle(
                    fontFamily: 'Literata',
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  )
                : null,
          ),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (widget.modern) return _modernBody();
            final content = Column(
              children: [
                if (widget.navigation != null) widget.navigation!,
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(widget.modern ? 'Taşı' : 'Fotoğraf'),
                        icon: widget.modern
                            ? null
                            : const Icon(LucideIcons.hand),
                      ),
                      ButtonSegment(
                        value: true,
                        label: const Text('İşaret'),
                        icon: widget.modern
                            ? null
                            : const Icon(LucideIcons.scan),
                      ),
                    ],
                    selected: {_markMode},
                    onSelectionChanged: _saving
                        ? null
                        : (value) => setState(() {
                            _abortGesture();
                            _markMode = value.single;
                          }),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _canvas(),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Uzaklaştır',
                      onPressed: _saving ? null : () => _zoom(.8),
                      icon: const Icon(LucideIcons.zoomOut),
                    ),
                    IconButton(
                      tooltip: 'Yakınlaştır',
                      onPressed: _saving ? null : () => _zoom(1.25),
                      icon: const Icon(LucideIcons.zoomIn),
                    ),
                    IconButton(
                      tooltip: 'Fotoğrafı sığdır',
                      onPressed: _saving
                          ? null
                          : () {
                              setState(_abortGesture);
                              _transform.value = Matrix4.identity();
                            },
                      icon: const Icon(LucideIcons.maximize),
                    ),
                    if (_box != null)
                      IconButton(
                        tooltip: 'Seçimi kaldır',
                        onPressed: _saving
                            ? null
                            : () => setState(() {
                                _box = null;
                                _editingId = null;
                              }),
                        icon: const Icon(LucideIcons.x),
                      ),
                  ],
                ),
                Expanded(
                  flex: 2,
                  child: PageBody(
                    children: [
                      if (_box != null)
                        AtlasPrimaryButton(
                          onPressed: _saving ? null : _choose,
                          child: const Text('Bu alanı seç'),
                        ),
                      const SizedBox(height: 16),
                      for (final region in _photo.regions)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: LabelIcon(region.label),
                          title: Text(region.title),
                          selected: _editingId == region.id,
                          onTap: _saving
                              ? null
                              : () => setState(() {
                                  _abortGesture();
                                  _editingId = region.id;
                                  _box = _displayCrop.toDisplayBox(region.box);
                                  _markMode = true;
                                }),
                          trailing: IconButton(
                            tooltip: '${region.title} işaretini sil',
                            onPressed: _saving
                                ? null
                                : () {
                                    final remaining = _photo.regions
                                        .where((r) => r.id != region.id)
                                        .toList();
                                    _persist(
                                      _photo.annotated(
                                        remaining,
                                        remaining.isEmpty
                                            ? PhotoDecision.unreviewed
                                            : PhotoDecision.marked,
                                      ),
                                    );
                                  },
                            icon: const Icon(LucideIcons.trash2),
                          ),
                        ),
                      if (_photo.regions.isNotEmpty)
                        AtlasPrimaryButton(
                          onPressed: _saving ? null : _complete,
                          child: Text(widget.completionLabel),
                        ),
                      if (_photo.regions.isEmpty) ...[
                        OutlinedButton(
                          onPressed: _saving
                              ? null
                              : () => _decision(PhotoDecision.notSeen),
                          child: const Text('Bu fotoğrafta şekil seçemedim'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _saving
                              ? null
                              : () => _decision(PhotoDecision.uncertain),
                          child: const Text('Emin değilim'),
                        ),
                        TextButton(
                          onPressed: _saving
                              ? null
                              : () => _decision(PhotoDecision.skipped),
                          child: const Text('Şimdilik geç'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
            if (!widget.modern ||
                (constraints.maxHeight >= 700 &&
                    MediaQuery.textScalerOf(context).scale(16) <= 21)) {
              return content;
            }
            return SingleChildScrollView(
              child: SizedBox(
                height: math.max(constraints.maxHeight, 840),
                child: content,
              ),
            );
          },
        ),
      ),
    ),
  );
}
