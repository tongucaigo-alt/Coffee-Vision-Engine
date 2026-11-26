import 'dart:async';

import 'annotation_page.dart';
import 'atlas_design.dart';
import 'label_picker.dart';
import 'models.dart';
import 'photo_navigation.dart';
import 'umay_home_tour.dart';
import 'package:flutter/material.dart';

const umayAnnotationSteps = <UmayTourStep>[
  UmayTourStep(
    target: 'annotation-viewport',
    message:
        'Bir şekil gördüğünde İşaret açıkken fotoğrafta o yere dokun. İki parmağınla büyütebilirsin.',
    targetLabel: 'Örnek fotoğraf. Tanıtıma devam et.',
  ),
  UmayTourStep(
    target: 'coffee-label-search',
    message:
        'Açılan listeden şeklin neye benzediğini seç. Adını yazarak da arayabilirsin; örneğin Kuş.',
  ),
  UmayTourStep(
    target: 'resize-corner-0',
    message:
        'İşaretin kutusunu köşelerinden düzelt, ortasından tutup taşı. Seçtiğin işareti Değiştir veya Kaldır ile düzenleyebilirsin.',
  ),
  UmayTourStep(
    target: 'coffee-save-only',
    message:
        'Şekil işaretlemek zorunda değilsin. Yalnız Kaydet ile fotoğraflarını ve seçtiklerini saklayıp sonra dönebilirsin.',
  ),
  UmayTourStep(
    target: 'coffee-create-fortune',
    message:
        'Hazır olduğunda Falımı Oluştur’u seçebilirsin. Bu örnek anlatımda kayıt veya fal oluşturulmaz.',
  ),
];

/// The guide has no app store, backend, camera, gallery or generation runtime.
class AnnotationGuideAudit {
  int draftChanges = 0, finishActions = 0, saveActions = 0, skipActions = 0;
  int photoChanges = 0, focusChanges = 0;
}

class UmayAnnotationGuide extends StatefulWidget {
  const UmayAnnotationGuide({
    required this.onFinish,
    this.audit,
    this.onPresented,
    super.key,
  });
  final void Function(bool completed) onFinish;
  final AnnotationGuideAudit? audit;
  final VoidCallback? onPresented;
  @override
  State<UmayAnnotationGuide> createState() => _UmayAnnotationGuideState();
}

class _UmayAnnotationGuideState extends State<UmayAnnotationGuide> {
  int _step = 0;
  late final _audit = widget.audit ?? AnnotationGuideAudit();
  @override
  Widget build(BuildContext context) => UmayHomeTour(
    steps: umayAnnotationSteps,
    onFinish: widget.onFinish,
    onPresented: widget.onPresented,
    onStepChanged: (step) => setState(() => _step = step),
    child: Theme(
      data: coffeeFlowTheme(Theme.of(context)),
      child: _AnnotationGuideScene(
        key: ValueKey(_step),
        step: _step,
        audit: _audit,
      ),
    ),
  );
}

class _AnnotationGuideScene extends StatefulWidget {
  const _AnnotationGuideScene({
    required this.step,
    required this.audit,
    super.key,
  });
  final int step;
  final AnnotationGuideAudit audit;
  @override
  State<_AnnotationGuideScene> createState() => _AnnotationGuideSceneState();
}

class _AnnotationGuideSceneState extends State<_AnnotationGuideScene> {
  final _pageKey = GlobalKey();
  BuildContext? _pageContext;

  bool get _hasRegion => [2, 3, 4].contains(widget.step);

  ContributionPhoto get _photo => ContributionPhoto(
    role: CaptureRole.free,
    localName: 'umay-guide-cup.jpg',
    checksum: 'sha256:${'a' * 64}',
    originalChecksum: 'sha256:${'a' * 64}',
    width: 1254,
    height: 1254,
    byteLength: 1,
    capturedAt: '2026-01-01T00:00:00Z',
    decision: _hasRegion ? PhotoDecision.marked : PhotoDecision.unreviewed,
    regions: _hasRegion
        ? [
            RegionAnnotation(
              id: 'guide-bird',
              label: 'bird',
              box: RegionBox(.42, .32, .24, .24),
            ),
          ]
        : const [],
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if ([2].contains(widget.step)) {
        _find<ChoiceChip>('coffee-region-guide-bird')?.onSelected?.call(true);
      }
      if (widget.step == 1) {
        unawaited(pickContributionLabel(_pageContext!).then<void>((_) {}));
      }
    });
  }

  // Configure only the disposable sample via the real controls' local callbacks.
  // Neither these setup actions nor the guide invoke a save or completion action.
  T? _find<T extends Widget>(String key) {
    T? result;
    void visit(Element e) {
      if (e.widget.key == ValueKey(key) && e.widget is T) {
        result = e.widget as T;
      }
      e.visitChildren(visit);
    }

    (_pageKey.currentContext as Element?)?.visitChildren(visit);
    return result;
  }

  @override
  Widget build(BuildContext context) => Navigator(
    onGenerateRoute: (_) => MaterialPageRoute<void>(
      builder: (pageContext) {
        _pageContext = pageContext;
        return AnnotationPage(
          key: _pageKey,
          modern: true,
          photo: _photo,
          image: const AssetImage('assets/guide/example-cup.png'),
          onSave: (_) async {
            widget.audit.draftChanges++;
          },
          onComplete: () {
            widget.audit.photoChanges++;
          },
          onFinish: () {
            widget.audit.finishActions++;
          },
          onSaveOnly: () {
            widget.audit.saveActions++;
          },
          onSkip: () {
            widget.audit.skipActions++;
          },
          onFocusChanged: (_) {
            widget.audit.focusChanges++;
          },
          navigation: Builder(
            builder: (context) => PhotoNavigation(
              index: 1,
              count: 3,
              overlay: true,
              bottomInset: MediaQuery.textScalerOf(context).scale(14) > 19
                  ? 80
                  : 8,
              onSelect: (_) {
                widget.audit.photoChanges++;
              },
            ),
          ),
        );
      },
    ),
  );
}
