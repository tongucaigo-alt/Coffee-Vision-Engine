import 'atlas_page_layout.dart';
import 'dart:io';
import 'dart:async';
import 'ai/ai_contract.dart' show playTestEnabled;
import 'photo_suitability.dart';
import 'package:coffee_camera/coffee_camera.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:uuid/uuid.dart';
import 'annotation_page.dart';
import 'local_store.dart';
import 'models.dart';
import 'service.dart';
import 'theme.dart';
import 'photo_view.dart';
import 'photo_navigation.dart';
import 'coffee_controls.dart';
import 'coffee_photo_layout.dart';
import 'gallery_import.dart';
import 'capture_settings.dart';
import 'cropped_photo.dart';
import 'dream_stone_pages.dart';
import 'atlas_design.dart';
import 'atlas_button_artwork.dart';
import 'atlas_home_atmosphere.dart';
import 'atlas_landing_layout.dart';
import 'atlas_home_hints.dart';
import 'annotation_sequence.dart';
import 'fortune_progress.dart';
import 'fortune_preparation.dart';
import 'opencv_traces.dart';
import 'user_profile_page.dart';
import 'user_profile_store.dart';
import 'record_summary.dart';
import 'local_revision_cache.dart';
import 'privacy_support.dart';
import 'umay_guide_scope.dart';
import 'umay_guide_catalog.dart';
import 'umay_annotation_guide.dart';
import 'umay_camera_guide.dart';
import 'umay_guide_illustration.dart';
import 'umay_validation_notice.dart';

part 'contribution_design.dart';
part 'photo_set_flow.dart';
part 'contribution_guides.dart';

enum RecordPreparationStatus {
  notRequested,
  ready,
  partial,
  empty,
  pending,
  failed,
}

enum _SavePhase { idle, saving, analyzing, saved, failed }

typedef CameraLauncher =
    Future<CameraCaptureResult?> Function(
      BuildContext context, {
      required CoffeeCameraConfig config,
      required String captureTitle,
      required String captureInstruction,
      Future<void> Function()? onFinishSequence,
    });

Future<CameraCaptureResult?> _openContributionCamera(
  BuildContext context, {
  required CoffeeCameraConfig config,
  required String captureTitle,
  required String captureInstruction,
  Future<void> Function()? onFinishSequence,
}) async {
  await showUmayLesson(
    context,
    id: 'camera',
    steps: umayCameraSteps,
    builder: (presented, finish) =>
        UmayCameraGuide(onPresented: presented, onFinish: finish),
  );
  if (!context.mounted) return null;
  return showCoffeeCamera(
    context,
    config: config,
    captureTitle: captureTitle,
    captureInstruction: captureInstruction,
    onFinishSequence: onFinishSequence,
  );
}

class ContributionHome extends StatefulWidget {
  const ContributionHome({
    required this.store,
    required this.service,
    this.onReview,
    this.onAiSettings,
    this.onOpenGuide,
    this.onRecorded,
    this.onReadFortune,
    this.onGenerateFortune,
    this.loadReadingFocus,
    this.onReadingFocusChanged,
    this.aiDescription,
    this.fortuneProgress,
    this.preparation,
    this.galleryPicker,
    this.photoSuitability,
    this.cameraLauncher,
    this.saucerLauncher,
    this.modern = false,
    this.tarotPage,
    this.tarotHistoryPage,
    this.moonPage,
    this.onConfirmedRecorded,
    this.recordState,
    this.recordStarred,
    this.loadRecordSummaries,
    this.loadAnnotationTraces,
    this.onAnnotationTraceShown,
    super.key,
  });
  final Future<TraceSet> Function(ContributionDraft)? loadAnnotationTraces;
  final Future<void> Function(ContributionDraft, ContributionPhoto)?
  onAnnotationTraceShown;
  final DraftStore store;
  final ContributionBackend service;
  final Future<void> Function()? onReview;
  final Future<void> Function()? onAiSettings;
  final Future<void> Function()? onOpenGuide;
  final Future<void> Function(Map<String, dynamic>)? onRecorded;
  final Future<void> Function(Map<String, dynamic>)? onReadFortune;
  final Future<void> Function(Map<String, dynamic>)? onGenerateFortune;
  final Future<String> Function(String rootId)? loadReadingFocus;
  final Future<void> Function(String rootId, String focus)?
  onReadingFocusChanged;
  final Future<String?> Function()? aiDescription;
  final ValueNotifier<FortuneProgress>? fortuneProgress;
  final FortunePreparationController? preparation;
  final GalleryPicker? galleryPicker;
  final PhotoSuitability? photoSuitability;
  final CameraLauncher? cameraLauncher;
  final Future<CameraCaptureResult?> Function(BuildContext)? saucerLauncher;
  final bool modern;
  final Widget? tarotPage;
  final Widget? tarotHistoryPage;
  final Widget? moonPage;
  final Future<RecordPreparationStatus> Function(
    Map<String, dynamic>,
    Set<String>,
  )?
  onConfirmedRecorded;
  final Future<String> Function(Map<String, dynamic>)? recordState;
  final Future<bool> Function(Map<String, dynamic>)? recordStarred;
  final RecordSummaryLoader? loadRecordSummaries;
  @override
  State<ContributionHome> createState() => _ContributionHomeState();
}

class _ContributionHomeState extends State<ContributionHome>
    with WidgetsBindingObserver {
  int _recordsSection = 0;
  var _recordsBucket = PageStorageBucket();
  final _recordsCache = RecordHistoryCache(
    canRetain: (snapshot) => snapshot.canRetain,
  );
  ContributionDraft? _draft;
  bool _loading = true, _busy = false, _resumePrompt = false;
  bool _fortuneWorkflow = false, _startChoiceOpen = false;
  bool _saucerChoiceOpen = false;
  VoidCallback? _galleryRetry;
  String? _galleryError;
  String? _error;
  int _uploaded = 0;
  bool _stopRequested = false;
  _SavePhase _savePhase = _SavePhase.idle;
  String get _saveLabel => switch (_savePhase) {
    _SavePhase.saving => 'Kaydediliyor…',
    _SavePhase.analyzing => 'Telve inceleniyor…',
    _SavePhase.saved => 'Kayıt tamamlandı',
    _SavePhase.failed => 'Kaydı Yeniden Dene',
    _SavePhase.idle => 'Gözlemleri Kaydet',
  };

  Widget _saveActions(bool enabled) => FutureBuilder<String?>(
    future: widget.aiDescription?.call(),
    builder: (context, snapshot) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.onGenerateFortune != null)
          AtlasPrimaryButton.icon(
            icon: const Icon(Icons.auto_awesome),
            onPressed: enabled && snapshot.data != null && _fortunePhotosReady
                ? () => _send(generate: true)
                : null,
            label: Text(
              _busy && _fortuneWorkflow
                  ? 'Hazırlanıyor…'
                  : widget.modern
                  ? 'Falımı Oluştur'
                  : 'Kaydet ve Falını Oluştur',
            ),
          ),
        if (widget.modern)
          _coffeeSecondaryActions(
            enabled ? () => _send() : null,
            extra: [
              if (snapshot.connectionState == ConnectionState.done &&
                  snapshot.data == null &&
                  widget.onAiSettings != null)
                CoffeeAction(
                  'Fal bağlantısını ayarla',
                  widget.onAiSettings,
                  icon: Icons.settings_outlined,
                ),
            ],
          )
        else
          TextButton(
            onPressed: enabled ? () => _send() : null,
            child: Text(
              widget.onGenerateFortune == null ? _saveLabel : 'Yalnız Kaydet',
            ),
          ),
        if (!widget.modern &&
            widget.onGenerateFortune != null &&
            snapshot.connectionState == ConnectionState.done &&
            snapshot.data == null)
          TextButton.icon(
            onPressed: widget.onAiSettings == null
                ? null
                : () async {
                    await widget.onAiSettings!();
                    _change(() {});
                  },
            icon: const Icon(Icons.settings_outlined),
            label: const Text('Fal bağlantısını ayarla'),
          ),
      ],
    ),
  );

  int _tab = 0;
  int _previewIndex = 0;
  bool _flowOpen = false, _sequenceRunning = false, _sameSample = false;
  final Set<String> _usable = {};
  final _photoChecks = <String, Map<String, dynamic>>{};
  final _checkingPhotos = <String>{};
  bool get _fortunePhotosReady =>
      !(widget.modern && widget.service.isOffline) ||
      (_draft != null &&
          _draft!.cups.isNotEmpty &&
          _draft!.photos.every(
            (p) => suitabilityAccepted(_photoChecks[suitabilityIdentity(p)], p),
          ));
  Future<void> _checkPhoto(ContributionPhoto p, {bool retry = false}) async {
    final key = suitabilityIdentity(p);
    if (!_checkingPhotos.add(key)) return;
    _change(() {});
    try {
      final value = await _suitability.assess(
        widget.store.file(p.localName),
        p,
        retry: retry,
      );
      if (!mounted ||
          _draft?.photos.any((v) => suitabilityIdentity(v) == key) != true) {
        return;
      }
      _change(() {
        _photoChecks[key] = value;
        if (suitabilityAccepted(value, p)) {
          _usable.add(_photoIdentity(p));
        } else {
          _usable.remove(_photoIdentity(p));
        }
      });
    } finally {
      _checkingPhotos.remove(key);
      _change(() {});
    }
  }

  late final _suitability =
      widget.photoSuitability ??
      PhotoSuitability(
        Directory('${widget.store.directory.parent.path}/photo-suitability'),
      );
  void _change(VoidCallback action) {
    if (mounted) setState(action);
  }

  late final _gallery = GalleryImport(
    widget.store,
    widget.galleryPicker ?? AndroidGalleryPicker(),
  );
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Also covers restoration or changes outside the active route.
      markLocalDataChanged();
      if (!_busy && !_loading) _sync();
    }
  }

  @override
  void didUpdateWidget(covariant ContributionHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.store, widget.store) ||
        !identical(oldWidget.service, widget.service)) {
      _recordsCache.invalidate();
      _recordsBucket = PageStorageBucket();
      _recordsSection = 0;
    }
  }

  Future<void> _load() async {
    try {
      _draft = await widget.store.load();
      if (widget.service.isOffline) {
        try {
          _draft = await _gallery.recover();
        } catch (error) {
          // Keep the old draft if a recovered selection cannot be decoded.
          if (mounted) {
            showNotice(
              context,
              error is GallerySelectionLimit
                  ? error.message
                  : 'Galeri seçimi tamamlanamadı. Önceki kayıtların korundu.',
            );
          }
        }
      }
      _resumePrompt = _draft != null && !_draft!.queued;
      await widget.store.pruneExpiredReceipts();
    } on LocalStoreRecovery catch (error) {
      _error = error.message;
    } catch (_) {
      _error =
          'Taslak okunamadı. Dosyaların korundu; destek için davet eden kişiye ulaş.';
    }
    if (mounted) {
      setState(() => _loading = false);
      if (widget.modern && widget.service.isOffline && _draft != null) {
        for (final p in _draft!.photos) {
          unawaited(_checkPhoto(p));
        }
      }
    }
    await _sync();
  }

  Future<void> _sync() async {
    if (_busy) return;
    try {
      for (final id in await widget.store.pendingDeletes()) {
        await widget.service.delete(id);
        await widget.store.acknowledgeDelete(id);
      }
      if (_draft?.queued == true && mounted) await _send();
    } catch (_) {
      /* Durable deletion requests are retried on resume. */
    }
  }

  String? _traceWarmupKey;
  Future<TraceSet>? _traceWarmup;
  Future<TraceSet> _warmTraces(ContributionDraft draft) {
    final key =
        '${draft.rootId}|${draft.photos.map(tracePhotoIdentity).join(';')}';
    if (_traceWarmupKey != key || _traceWarmup == null) {
      _traceWarmupKey = key;
      _traceWarmup =
          (widget.loadAnnotationTraces?.call(draft) ??
                  Future.value(TraceSet.empty))
              .catchError((Object _) => TraceSet.empty);
    }
    return _traceWarmup!;
  }

  Future<void> _save(ContributionDraft next) async {
    await widget.store.save(next);
    if (mounted) {
      setState(() {
        if (_draft?.id != next.id) _savePhase = _SavePhase.idle;
        _draft = next;
      });
      if (widget.modern && next.photos.isNotEmpty && !next.queued) {
        unawaited(_warmTraces(next));
      }
      if (widget.modern && widget.service.isOffline) {
        for (final p in next.photos) {
          unawaited(_checkPhoto(p));
        }
      }
    }
  }

  Future<bool> _consent() async {
    if (widget.service.isOffline && await widget.store.hasLocalAcceptance()) {
      return true;
    }
    if (!mounted) return false;
    bool adult = false, permission = false;
    final accepted =
        await showAtlasDialog<bool>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, change) => AlertDialog(
              title: Text(
                widget.service.isOffline ? 'Başlamadan önce' : 'Katkı iznin',
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.service.isOffline && widget.onReadFortune != null
                          ? 'Fotoğrafların ve ilk gözlemlerin bu telefonda saklanır. Fal oluşturmayı seçersen yalnız metinsel özet fal hizmetine iletilir.'
                          : widget.service.isOffline
                          ? 'Fotoğrafların ve işaretlerin yalnız bu telefonda saklanacak.'
                          : 'Fincan fotoğrafların ve işaretlerin Atlas ekibi tarafından incelenecek; ileride şekil tanıma sistemini geliştirmekte kullanılabilecek. Katkın herkese açık paylaşılmayacak. En fazla 180 gün saklanacak. Gönderdiklerim ekranından silebilirsin.',
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('18 yaşındayım veya daha büyüğüm.'),
                      value: adult,
                      onChanged: (v) => change(() => adult = v!),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        widget.service.isOffline
                            ? 'Yerel kayıt ve fal hizmeti açıklamasını okudum.'
                            : 'Kendi çektiğim fotoğrafların ve işaretlerimin bu amaçla kullanılmasına izin veriyorum.',
                      ),
                      value: permission,
                      onChanged: (v) => change(() => permission = v!),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Vazgeç'),
                ),
                AtlasPrimaryButton(
                  onPressed: adult && permission
                      ? () => Navigator.pop(context, true)
                      : null,
                  child: const Text('Devam et'),
                ),
              ],
            ),
          ),
        ) ??
        false;
    if (accepted && widget.service.isOffline) {
      await widget.store.acceptLocalUse();
    }
    return accepted;
  }

  Future<void> _new({String? groupId}) async {
    if (_busy || _draft != null || !await _consent()) return;
    _resumePrompt = false;
    final id = const Uuid().v4(),
        now = DateTime.now().toUtc().toIso8601String();
    await _save(
      ContributionDraft(
        id: id,
        rootId: id,
        groupId: groupId ?? const Uuid().v4(),
        createdAt: now,
        consentedAt: now,
        kind: widget.service.isOffline
            ? (widget.modern
                  ? ContributionKind.photoSet
                  : ContributionKind.freeThreeAngle)
            : ContributionKind.threeAngle,
      ),
    );
  }

  Future<void> _capture(CaptureRole role) async {
    if (_busy || _draft == null || _draft!.queued) return;
    setState(() => _busy = true);
    try {
      final result = await (widget.cameraLauncher ?? _openContributionCamera)(
        context,
        config: cameraConfigForRole(role),
        captureTitle:
            '${_draft!.captureRoles.indexOf(role) + 1} / 3 · ${cameraCaptureTitle(role)}',
        captureInstruction: cameraCaptureInstruction(role),
        onFinishSequence:
            widget.modern &&
                _sequenceRunning &&
                _draft!.isSet &&
                !_draft!.isGallery &&
                _draft!.cups.isNotEmpty &&
                _draft!.photo(role) == null
            ? () async {
                await _save(
                  _draft!.copy(
                    captureSequenceFinished: true,
                    cupSelectionDone: true,
                  ),
                );
              }
            : null,
      );
      if (result == null) return;
      final imported = await widget.store.importCapture(
        role,
        result,
        preserveDisplayCrop: widget.service.isOffline,
      );
      final photo = _draft!.isSet
          ? imported.asSetPhoto(photoId: _draft!.photo(role)?.id, angle: role)
          : imported;
      await _suitability.recordCaptureEvidence(photo, result);
      await _save(_draft!.withPhoto(photo));
      if (widget.modern) {
        _usable.removeWhere(
          (key) =>
              !_draft!.photos.any((p) => '${p.localName}|${p.checksum}' == key),
        );
        _sameSample = false;
      }
      try {
        await widget.store.releaseCapture(result);
        await widget.store.collectOrphans();
      } catch (_) {
        /* Keep the durable photo even if cache cleanup fails. */
      }
    } catch (_) {
      if (mounted) {
        showNotice(
          context,
          'Fotoğraf kaydedilemedi. Önceki çekimlerin duruyor.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _annotate(ContributionPhoto photo) async {
    if (_busy || _draft?.queued == true) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AnnotationPage(
          modern: widget.modern,
          photo: photo,
          image: FileImage(widget.store.file(photo.localName)),
          displayCrop: photo.visibleCrop,
          onSave: (p) => _save(_draft!.withPhoto(p)),
        ),
      ),
    );
  }

  Future<void> _pickGallery({bool replace = false}) async {
    if (widget.modern && !replace) {
      await _startSetGallery();
      return;
    }
    if (_busy || !widget.service.isOffline || _draft?.queued == true) return;
    if (!replace && _draft != null) {
      final discard = await showAtlasDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Yarım kalan çalışman var'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Çalışmaya dön'),
            ),
            AtlasPrimaryButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Taslağı sil ve galeriye geç'),
            ),
          ],
        ),
      );
      if (discard != true) {
        if (mounted) setState(() => _resumePrompt = false);
        return;
      }
      await widget.store.clear();
      if (mounted) setState(() => _draft = null);
    }
    if (!replace && !await _consent()) return;
    if (!mounted) return;
    final now = DateTime.now().toUtc().toIso8601String();
    final id = const Uuid().v4();
    final base = replace
        ? _draft!
        : ContributionDraft(
            id: id,
            rootId: id,
            groupId: const Uuid().v4(),
            createdAt: now,
            consentedAt: now,
            kind: ContributionKind.gallerySingle,
          );
    setState(() => _busy = true);
    ContributionDraft? imported;
    try {
      imported = await _gallery.select(base);
      if (mounted && imported != null) {
        setState(() {
          _draft = imported;
          _resumePrompt = false;
        });
      }
    } catch (_) {
      if (mounted) {
        showNotice(
          context,
          'Fotoğraf okunamadı veya kaydedilemedi. Önceki kayıtların korundu.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && imported != null) await _annotate(imported.photos.single);
  }

  Future<void> _send({bool generate = false}) async {
    if (_busy || _draft?.reviewed != true) return;
    if (generate && !_fortunePhotosReady) return;
    setState(() {
      _busy = true;
      _uploaded = 0;
      _savePhase = _SavePhase.saving;
      _fortuneWorkflow = true;
    });
    widget.fortuneProgress?.value = const FortuneProgress(FortunePhase.saving);
    _stopRequested = false;
    final presentation = widget.preparation;
    if (generate && presentation?.attached == true) {
      presentation!.begin(
        requireMarkedPhotos: widget.loadAnnotationTraces != null,
        photos: _draft!.photos,
        imageFor: (p) => FileImage(widget.store.file(p.localName)),
        onCancel: () => _stopRequested = true,
      );
      final traceEpoch = presentation.epoch;
      // Paint the blocking preparation surface before starting local work.
      await WidgetsBinding.instance.endOfFrame;
      if (!_stopRequested) {
        unawaited(
          _warmTraces(_draft!).then(
            (set) => presentation.updateTraces(
              set,
              complete: true,
              epoch: traceEpoch,
            ),
          ),
        );
      }
    }
    var receiptSaved = false;
    try {
      if (_stopRequested) return;
      await _save(_draft!.copy(queued: true));
      final row = await widget.service.submit(
        _draft!,
        (p) => widget.store.file(p.localName).readAsBytes(),
        (count) {
          if (mounted) setState(() => _uploaded = count);
        },
      );
      final confirmed =
          (widget.modern || _sameSample || _draft!.photos.length == 1)
          // Modern photos belong to one working set, independently of suitability.
          // onConfirmedRecorded reads each actual assessment; no usability tick
          // is synthesized, including when a check failed.
          ? _draft!.photos.map(_photoIdentity).toSet()
          : <String>{};
      await widget.store.saveReceipt(row);
      receiptSaved = true;
      await widget.store.clear();
      var preparation = RecordPreparationStatus.notRequested;
      // The receipt is durable before analysis starts. A later failure must
      // never be presented as a failed save or trigger another submission.
      try {
        if (!_stopRequested && widget.onRecorded != null) {
          _change(() => _savePhase = _SavePhase.analyzing);
          await widget.onRecorded!(row);
          if (((row['document'] as Map)['photos'] as List).isNotEmpty) {
            preparation = RecordPreparationStatus.pending;
          }
        }
        if (!_stopRequested &&
            confirmed.length ==
                ((row['document'] as Map)['photos'] as List).length &&
            widget.onConfirmedRecorded != null) {
          preparation = await widget.onConfirmedRecorded!(row, confirmed);
        }
      } catch (_) {
        preparation = RecordPreparationStatus.failed;
      }
      final savedExplanation = switch (preparation) {
        RecordPreparationStatus.ready =>
          'Gözlemlerin kaydedildi ve telve incelemesi tamamlandı. Falını oluşturabilirsin.',
        RecordPreparationStatus.partial =>
          'Kayıt saklandı; bazı fotoğrafların analizi tamamlanamadı. Kullanılabilir verilerle devam edebilir veya incelemeden yeniden deneyebilirsin.',
        RecordPreparationStatus.empty =>
          'Kayıt saklandı. Fal için kullanılabilir gözlem veya fiziksel bulgu oluşmadı.',
        RecordPreparationStatus.failed =>
          'Kayıt saklandı; analiz tamamlanamadı. Kayıtlarım ekranındaki aynı kayıttan yeniden deneyebilirsin.',
        RecordPreparationStatus.pending =>
          'Gözlemlerin kaydedildi. Fotoğraf teyitlerini tamamlayıp yerel incelemeye devam edebilirsin.',
        RecordPreparationStatus.notRequested =>
          'Gözlemlerin telefonda saklandı.',
      };
      if (mounted) {
        setState(() {
          _draft = null;
          _savePhase = _SavePhase.saved;
          _flowOpen = false;
          _usable.clear();
          _sameSample = false;
        });
        ScaffoldMessenger.of(context).clearSnackBars();
        if (!generate || _stopRequested) {
          showNotice(
            context,
            widget.service.isOffline
                ? savedExplanation
                : 'Gönderildi. Katkın için teşekkür ederiz.',
          );
        }
        if (generate && !_stopRequested && widget.onGenerateFortune != null) {
          await widget.onGenerateFortune!(row);
        } else if (!generate &&
            !widget.modern &&
            widget.onReadFortune != null &&
            ((row['document'] as Map)['photos'] as List).isNotEmpty) {
          final open = await showAtlasDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Kayıt tamamlandı'),
              content: Text(savedExplanation),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Daha sonra'),
                ),
                AtlasPrimaryButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(
                    preparation == RecordPreparationStatus.failed ||
                            preparation == RecordPreparationStatus.pending ||
                            preparation == RecordPreparationStatus.empty
                        ? 'İncelemeyi Aç'
                        : 'Fal oluştur',
                  ),
                ),
              ],
            ),
          );
          if (open == true) {
            try {
              await widget.onReadFortune!(row);
            } catch (_) {
              if (mounted) {
                showNotice(
                  context,
                  'Kayıt korundu. Kayıtlarım ekranından yeniden deneyebilirsin.',
                );
              }
            }
          }
        }
      }
    } catch (e) {
      _change(() {
        _savePhase = receiptSaved ? _SavePhase.saved : _SavePhase.failed;
        _fortuneWorkflow = false;
      });
      presentation?.finish();
      if (mounted && generate) {
        await showAtlasDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(receiptSaved ? 'Kayıt korundu' : 'Kayıt tamamlanamadı'),
            content: Text(
              receiptSaved
                  ? 'Kaydın telefonda duruyor. Kayıtlarım ekranından aynı kayıtla yeniden deneyebilirsin.'
                  : 'Fotoğrafların ve işaretlerin taslakta duruyor. Ekrana dönüp yeniden deneyebilirsin.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tamam'),
              ),
            ],
          ),
        );
      } else if (mounted) {
        showNotice(
          context,
          receiptSaved
              ? 'Kayıt saklandı; ekran güncellenemedi. Kayıtlarım üzerinden açabilirsin.'
              : e is ContributionFailure
              ? e.message
              : 'Kayıt tamamlanamadı. Çalışman telefonda duruyor. Tekrar deneyebilirsin.',
        );
      }
    } finally {
      presentation?.finish();
      if (mounted) {
        setState(() {
          _busy = false;
          _fortuneWorkflow = false;
        });
      }
    }
  }

  Future<void> _discard() async {
    final yes = await showAtlasDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Bu taslak silinsin mi?'),
        content: const Text('Çekimleri ve işaretleri yeniden yapman gerekir.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Çekime dön'),
          ),
          AtlasPrimaryButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Taslağı sil'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    if (_draft!.queued) {
      try {
        await widget.service.call('cancel', {'id': _draft!.id});
      } catch (_) {
        if (mounted) {
          showNotice(
            context,
            'Gönderimi iptal etmek için internet bağlantısı gerekiyor.',
          );
        }
        return;
      }
    }
    await widget.store.clear();
    if (mounted) setState(() => _draft = null);
  }

  Future<void> _history() async {
    if (_busy) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ContributionHistory(
          onReadFortune: widget.onReadFortune,
          onGenerateFortune: widget.onGenerateFortune,
          recordStarred: widget.recordStarred,
          recordState: widget.recordState,
          loadRecordSummaries: widget.loadRecordSummaries,
          store: widget.store,
          service: widget.service,
          canStart: _draft == null,
          onRepeat: (group) async {
            Navigator.pop(context);
            await _new(groupId: group);
          },
          onEdit: (row) async {
            final old = ContributionDraft.fromJson(
              Map<String, dynamic>.from(row['document'] as Map),
            );
            for (final photo in old.photos) {
              if (!await widget.store.file(photo.localName).exists()) {
                final bytes = await widget.service.readPhoto(old.id, photo);
                await widget.store
                    .file(photo.localName)
                    .writeAsBytes(bytes, flush: true);
              }
            }
            await _save(
              ContributionDraft(
                id: const Uuid().v4(),
                rootId: old.rootId,
                groupId: old.groupId,
                revision: old.revision + 1,
                supersedesId: old.id,
                createdAt: DateTime.now().toUtc().toIso8601String(),
                consentedAt: old.consentedAt,
                kind: old.kind,
                photos: old.photos,
              ),
            );
            if (mounted) Navigator.pop(context);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.modern &&
        widget.preparation?.attached != true &&
        widget.preparation?.active != true &&
        _fortuneWorkflow &&
        _busy &&
        _draft != null &&
        widget.fortuneProgress != null) {
      return atlasScaffold(
        appBar: AppBar(title: const Text('Fincanının Hikâyesi')),
        body: ValueListenableBuilder<FortuneProgress>(
          valueListenable: widget.fortuneProgress!,
          builder: (_, progress, _) => FortuneScan(
            progress: _stopRequested
                ? const FortuneProgress(FortunePhase.cancelled)
                : progress,
            photos: _draft!.photos,
            onCancel: () => setState(() {
              _stopRequested = true;
              widget.fortuneProgress!.value = const FortuneProgress(
                FortunePhase.cancelled,
              );
            }),
            imageFor: (p) => FileImage(widget.store.file(p.localName)),
          ),
        ),
      );
    }
    if (widget.modern) return _buildAtlas();
    final draft = _draft;
    return atlasScaffold(
      appBar: AppBar(
        title: Text(
          widget.service.isOffline ? 'Atlas Katkı · Yerel' : 'Atlas Katkı',
        ),
        actions: [
          IconButton(
            tooltip: 'Gönderdiklerim',
            onPressed: _busy ? null : _history,
            icon: const Icon(LucideIcons.history),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : PageBody(
              children: [
                if (widget.onAiSettings != null)
                  OutlinedButton(
                    onPressed: _busy ? null : widget.onAiSettings,
                    child: const Text('AI Laboratuvarı'),
                  ),
                if (widget.onReview != null) ...[
                  AtlasPrimaryButton.icon(
                    onPressed: _busy ? null : widget.onReview,
                    icon: const Icon(LucideIcons.scanSearch),
                    label: const Text('Fincanı incele'),
                  ),
                  const SizedBox(height: 12),
                ],
                if (widget.service.isOffline && _error == null) ...[
                  OutlinedButton.icon(
                    onPressed: _busy || _loading ? null : () => _pickGallery(),
                    icon: const Icon(LucideIcons.image),
                    label: const Text('Galeriden fotoğraf seç'),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  )
                else if (draft == null) ...[
                  const SizedBox(height: 24),
                  const Icon(
                    LucideIcons.coffee,
                    size: 72,
                    color: Color(0xff186354),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Bir fincan,\nfarklı şekiller.',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Fincanını üç açıdan çek, gördüğün şekilleri paylaş.',
                  ),
                  const SizedBox(height: 32),
                  AtlasPrimaryButton.icon(
                    onPressed: () => _new(),
                    icon: const Icon(LucideIcons.camera),
                    label: const Text('Fincan çek'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _history,
                    icon: const Icon(LucideIcons.history),
                    label: Text(
                      widget.service.isOffline
                          ? 'Kayıtlarım'
                          : 'Gönderdiklerim',
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    widget.onReadFortune != null
                        ? 'Gözlemlerini kaydettikten sonra seçtiğin AI ile fal deneyebilirsin. Fotoğrafların telefonda kalır.'
                        : 'Bu denemede fal yorumu verilmez. Katkıların şekil araştırmasına yardımcı olur.',
                  ),
                ] else if (_resumePrompt) ...[
                  const SizedBox(height: 24),
                  const Icon(LucideIcons.coffee, size: 72),
                  const SizedBox(height: 24),
                  Text(
                    draft.isGallery
                        ? 'Fotoğrafın seni bekliyor'
                        : 'Fincanın seni bekliyor',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${draft.photos.length} / ${draft.requiredPhotos} fotoğraf kayıtlı',
                  ),
                  const SizedBox(height: 24),
                  AtlasPrimaryButton.icon(
                    onPressed: () => setState(() => _resumePrompt = false),
                    icon: const Icon(LucideIcons.play),
                    label: const Text('Kaldığın yerden devam et'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _history,
                    icon: const Icon(LucideIcons.history),
                    label: Text(
                      widget.service.isOffline
                          ? 'Kayıtlarım'
                          : 'Gönderdiklerim',
                    ),
                  ),
                ] else ...[
                  Text(
                    draft.complete
                        ? 'Gördüğün şekilleri seç'
                        : 'Fincanını üç açıdan çek',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${draft.photos.length} / ${draft.requiredPhotos} fotoğraf hazır',
                  ),
                  const SizedBox(height: 20),
                  if (draft.isGallery) ...[
                    for (final p in draft.photos) ...[
                      AspectRatio(
                        aspectRatio: 4 / 3,
                        child: Image.file(
                          widget.store.file(p.localName),
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) =>
                              const Center(child: Text('Fotoğraf açılamadı.')),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(_decisionText(p)),
                      OutlinedButton(
                        onPressed: _busy || draft.queued
                            ? null
                            : () => _annotate(p),
                        child: const Text('İşaretleri gözden geçir'),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: _busy || draft.queued
                          ? null
                          : () => _pickGallery(replace: true),
                      icon: const Icon(LucideIcons.image),
                      label: const Text('Başka fotoğraf seç'),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (!draft.isGallery)
                    for (final role in draft.captureRoles) ...[
                      if (draft.photo(role) case final p?)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        role.title,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleLarge,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: '${role.title} yeniden çek',
                                      onPressed: _busy || draft.queued
                                          ? null
                                          : () => _capture(role),
                                      icon: const Icon(LucideIcons.rotateCcw),
                                    ),
                                  ],
                                ),
                                AspectRatio(
                                  aspectRatio: p.displayCrop == null
                                      ? 4 / 3
                                      : p.visibleCrop.aspectRatio(
                                          p.width,
                                          p.height,
                                        ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: p.displayCrop == null
                                        ? Image.file(
                                            widget.store.file(p.localName),
                                            fit: BoxFit.contain,
                                            errorBuilder: (_, _, _) => const Center(
                                              child: Text(
                                                'Fotoğraf açılamadı. Yeniden çek.',
                                              ),
                                            ),
                                          )
                                        : CroppedPhoto(
                                            image: FileImage(
                                              widget.store.file(p.localName),
                                            ),
                                            photoWidth: p.width,
                                            photoHeight: p.height,
                                            crop: p.visibleCrop,
                                            errorBuilder: (_, _, _) => const Center(
                                              child: Text(
                                                'Fotoğraf açılamadı. Yeniden çek.',
                                              ),
                                            ),
                                          ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(_decisionText(p)),
                                const SizedBox(height: 8),
                                OutlinedButton(
                                  onPressed: _busy || draft.queued
                                      ? null
                                      : () => _annotate(p),
                                  child: Text(
                                    p.decision == PhotoDecision.unreviewed
                                        ? 'Şekil işaretle'
                                        : 'İşaretleri gözden geçir',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (draft.captureRoles.indexOf(role) ==
                          draft.photos.length) ...[
                        Text(
                          role.title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        CaptureGuide(role),
                        const SizedBox(height: 8),
                        Text(cameraCaptureTitle(role)),
                        const SizedBox(height: 4),
                        Text(cameraCaptureInstruction(role)),
                        const SizedBox(height: 12),
                        AtlasPrimaryButton.icon(
                          onPressed: _busy ? null : () => _capture(role),
                          icon: const Icon(LucideIcons.camera),
                          label: Text('${role.title} çek'),
                        ),
                      ],
                      const SizedBox(height: 16),
                    ],
                  if (_busy) ...[
                    const LinearProgressIndicator(),
                    const SizedBox(height: 8),
                    Text(
                      _uploaded > 0
                          ? '$_uploaded / ${draft.requiredPhotos} fotoğraf hazır'
                          : 'İşlem sürüyor…',
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (draft.complete)
                    AtlasPrimaryButton.icon(
                      onPressed: !_busy && draft.reviewed ? _send : null,
                      icon: const Icon(LucideIcons.send),
                      label: Text(
                        widget.service.isOffline
                            ? 'Telefona kaydet'
                            : draft.queued
                            ? 'Gönderimi tekrar dene'
                            : 'Gönder',
                      ),
                    ),
                  if (draft.complete && !draft.reviewed)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        draft.isGallery
                            ? 'Kaydetmeden önce fotoğrafı gözden geçir.'
                            : 'Göndermeden önce üç fotoğrafı da gözden geçir. Şekil bulman gerekmiyor.',
                      ),
                    ),
                  TextButton(
                    onPressed: _busy ? null : _discard,
                    child: const Text('Taslağı sil'),
                  ),
                ],
              ],
            ),
    );
  }
}

String _decisionText(ContributionPhoto p) => switch (p.decision) {
  PhotoDecision.unreviewed => 'Henüz gözden geçirilmedi',
  PhotoDecision.marked => p.regions.map((r) => r.title).join(' · '),
  PhotoDecision.uncertain => 'Emin değilim',
  PhotoDecision.notSeen => 'Şekil seçemedim',
  PhotoDecision.skipped => 'Şimdilik geçildi',
};

class ContributionHistory extends StatefulWidget {
  const ContributionHistory({
    required this.store,
    required this.service,
    required this.canStart,
    required this.onRepeat,
    required this.onEdit,
    this.onReadFortune,
    this.onGenerateFortune,
    this.modern = false,
    this.embedded = false,
    this.onlyRoot,
    this.currentDraft,
    this.onContinue,
    this.recordState,
    this.recordStarred,
    this.loadRecordSummaries,
    this.historyCache,
    super.key,
  });
  final DraftStore store;
  final ContributionBackend service;
  final bool canStart;
  final Future<void> Function(String) onRepeat;
  final Future<void> Function(Map<String, dynamic>) onEdit;
  final Future<void> Function(Map<String, dynamic>)? onReadFortune;
  final Future<void> Function(Map<String, dynamic>)? onGenerateFortune;
  final bool modern, embedded;
  final String? onlyRoot;
  final ContributionDraft? currentDraft;
  final Future<void> Function()? onContinue;
  final Future<String> Function(Map<String, dynamic>)? recordState;
  final Future<bool> Function(Map<String, dynamic>)? recordStarred;
  final RecordSummaryLoader? loadRecordSummaries;
  final RecordHistoryCache? historyCache;
  @override
  State<ContributionHistory> createState() => _ContributionHistoryState();
}

class _ContributionHistoryState extends State<ContributionHistory>
    with WidgetsBindingObserver {
  int _filter = 0;
  final Map<String, String> _recordStates = {};
  void _changeFilter(int filter) {
    setState(() => _filter = filter);
    PageStorage.maybeOf(
      context,
    )?.writeState(context, filter, identifier: 'coffee-history-filter');
  }

  bool _restoredFilter = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_restoredFilter || widget.onlyRoot != null) return;
    _restoredFilter = true;
    _filter =
        PageStorage.maybeOf(
              context,
            )?.readState(context, identifier: 'coffee-history-filter')
            as int? ??
        0;
  }

  List<Map<String, dynamic>> _rows = [];
  bool _busy = false;
  String? _message;
  int _refreshRun = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshRun++;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      markLocalDataChanged();
      _refresh();
    }
  }

  @override
  void didUpdateWidget(covariant ContributionHistory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.store, widget.store) ||
        !identical(oldWidget.service, widget.service) ||
        !identical(oldWidget.historyCache, widget.historyCache) ||
        oldWidget.onlyRoot != widget.onlyRoot) {
      _refreshRun++;
      _refreshing = null;
      _rows = [];
      _recordStates.clear();
      _starredRoots.clear();
      _message = null;
      _filter = 0;
      _refresh();
    }
  }

  Future<void> _openFortune(Map<String, dynamic> row) async {
    final state = _recordStates[row['root_id']];
    final read = state == 'Fal hazır' || state == RecordSummary.unreadable;
    final action = read
        ? widget.onReadFortune
        : widget.onGenerateFortune ?? widget.onReadFortune;
    await action?.call(row);
  }

  String _fortuneActionLabel(Map<String, dynamic> row) =>
      switch (_recordStates[row['root_id']]) {
        'Fal hazır' => 'Falını Oku',
        RecordSummary.unreadable => 'Kayıtlı Falları Oku',
        _ => 'Fal Oluştur',
      };

  Widget _readPrevious(Map<String, dynamic> row) =>
      _recordStates[row['root_id']] == 'Önceki kayda ait fal' &&
          widget.onReadFortune != null
      ? TextButton(
          onPressed: _busy
              ? null
              : () => _act(() => widget.onReadFortune!(row)),
          child: const Text('Kayıtlı Falları Oku'),
        )
      : const SizedBox.shrink();
  final Set<String> _starredRoots = {};
  Future<void>? _refreshing;
  Future<void> _refresh({bool force = false}) {
    if (force) widget.historyCache?.invalidate();
    if (_refreshing != null) return _refreshing!;
    late final Future<void> work;
    work = _refreshHistory().whenComplete(() {
      if (identical(_refreshing, work)) _refreshing = null;
    });
    _refreshing = work;
    return work;
  }

  Future<void> _refreshHistory() async {
    final run = ++_refreshRun;
    final cached = widget.historyCache?.value;
    if (cached != null) {
      _applyHistory(cached);
      return;
    }
    setState(() => _busy = true);
    final snapshot = widget.historyCache == null
        ? await _readHistory()
        : await widget.historyCache!.load(_readHistory);
    if (!mounted || run != _refreshRun) return;
    _applyHistory(snapshot);
  }

  void _applyHistory(RecordHistorySnapshot snapshot) {
    if (!mounted) return;
    setState(() {
      _rows = snapshot.rows
          .where(
            (row) =>
                widget.onlyRoot == null || row['root_id'] == widget.onlyRoot,
          )
          .toList();
      _message = snapshot.message;
      _recordStates
        ..clear()
        ..addAll(snapshot.states);
      _starredRoots
        ..clear()
        ..addAll(snapshot.stars);
      _busy = false;
    });
  }

  Future<RecordHistorySnapshot> _readHistory() async {
    final source = widget;
    var rows = <Map<String, dynamic>>[];
    final stars = <String>{};
    final states = <String, String>{};
    String? message;
    try {
      try {
        rows = await source.service.list();
      } catch (_) {
        rows = await source.store.receipts();
        message = 'Bağlantı yok. Telefonda kayıtlı gönderimler gösteriliyor.';
      }
      final deleted = (await source.store.pendingDeletes()).toSet();
      rows = rows.where((r) => !deleted.contains(r['root_id'])).toList();
      if (source.historyCache == null && source.onlyRoot != null) {
        rows = rows.where((r) => r['root_id'] == source.onlyRoot).toList();
      }
      if (source.loadRecordSummaries != null) {
        final summaries = await source.loadRecordSummaries!(rows);
        for (final row in rows) {
          final root = row['root_id'] as String;
          final summary = summaries[root];
          states[root] = summary?.state ?? RecordSummary.unreadable;
          if (summary?.starred == true) stars.add(root);
        }
      } else {
        for (final row in rows) {
          final root = row['root_id'] as String;
          if (await source.recordStarred?.call(row) == true) stars.add(root);
          if (source.recordState != null) {
            try {
              states[root] = await source.recordState!(row);
            } catch (_) {
              states[root] = RecordSummary.unreadable;
            }
          }
        }
      }
    } catch (_) {
      message =
          'Kayıt bilgileri tamamen okunamadı. Verilerin korundu. Yenileyerek tekrar deneyebilirsin.';
      stars.clear();
      for (final row in rows) {
        states[row['root_id'] as String] = RecordSummary.unreadable;
      }
    }
    return RecordHistorySnapshot(
      rows: rows,
      states: states,
      stars: stars,
      message: message,
    );
  }

  Future<void> _remove(Map<String, dynamic> row) async {
    final yes = await showAtlasDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Katkın silinsin mi?'),
        content: Text(
          widget.service.isOffline
              ? 'Bu katkının tüm kayıtları telefondan silinecek. Daha önce dışarı aktardığın paketleri ayrıca silmelisin.'
              : 'Bu katkının kullanım izni geri çekilecek. İnternet yoksa istek bağlantı geldiğinde gönderilecek.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          AtlasPrimaryButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Katkımı sil'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    final root = row['root_id'] as String;
    await widget.store.queueDelete(root);
    try {
      await widget.service.delete(root);
      await widget.store.acknowledgeDelete(root);
      await widget.store.collectOrphans();
    } catch (_) {
      if (mounted) {
        showNotice(
          context,
          'Silme isteği telefona kaydedildi. Bağlantı geldiğinde iletilecek.',
        );
      }
    }
    await _refresh();
  }

  Future<void> _act(Future<void> Function() operation) async {
    setState(() => _busy = true);
    try {
      await operation();
      if (mounted) await _refresh();
    } catch (_) {
      if (mounted) {
        showNotice(context, 'İşlem tamamlanamadı. Bağlantını kontrol et.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.onlyRoot != null
      ? UmayGuideOnce(
          id: 'record-detail',
          steps: umayRecordDetailSteps,
          ready: !_busy && _message == null,
          child: _buildHistoryBody(context),
        )
      : _buildHistoryBody(context);

  Widget _buildHistoryBody(BuildContext context) =>
      widget.modern && widget.onlyRoot == null
      ? (widget.embedded
            ? _atlasHistory()
            : atlasScaffold(
                appBar: AppBar(title: const Text('Kayıtlarım')),
                body: _atlasHistory(),
              ))
      : atlasScaffold(
          appBar: AppBar(
            title: Text(
              widget.service.isOffline ? 'Kayıtlarım' : 'Gönderdiklerim',
            ),
            actions: [
              IconButton(
                tooltip: 'Yenile',
                onPressed: _busy ? null : () => _refresh(force: true),
                icon: const Icon(LucideIcons.refreshCw),
              ),
            ],
          ),
          body: PageBody(
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (_message != null) Text(_message!),
              if (!_busy && _rows.isEmpty)
                Text(
                  widget.service.isOffline
                      ? 'Henüz tamamlanmış kaydın yok.'
                      : 'Henüz gönderilmiş katkın yok.',
                ),
              for (var i = 0; i < _rows.length; i++) ...[
                if (widget.modern) ...[
                  Text(
                    _recordStates[_rows[i]['root_id']] ?? 'Telefona kaydedildi',
                  ),
                  if (widget.onReadFortune != null)
                    AtlasPrimaryButton(
                      key: ValueKey(
                        '${_fortuneActionLabel(_rows[i]).toLowerCase().contains('oku') ? 'record-read-fortune' : 'record-create-fortune'}-${_rows[i]['id']}',
                      ),
                      onPressed: _busy
                          ? null
                          : () => _act(() => _openFortune(_rows[i])),
                      child: Text(_fortuneActionLabel(_rows[i])),
                    ),
                  _readPrevious(_rows[i]),
                  const SizedBox(height: 12),
                  for (final p in ContributionDraft.fromJson(
                    Map<String, dynamic>.from(_rows[i]['document'] as Map),
                  ).photos)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: MarkedPhoto(
                        key: ValueKey(
                          'record-detail-photos-${_rows[i]['id']}-${p.fileKey}',
                        ),
                        photo: p,
                        image: FileImage(widget.store.file(p.localName)),
                        displayCrop: p.visibleCrop,
                        maxPreviewHeight: 240,
                      ),
                    ),
                ],
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${(_rows[i]['document'] as Map)['kind'] == 'gallerySingle' ? 'Galeri fotoğrafı' : 'Fincan'} ${_rows.length - i}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          (_rows[i]['submitted_at'] as String? ?? '')
                              .split('T')
                              .first,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          ((_rows[i]['document'] as Map)['photos'] as List)
                              .expand((p) => (p['regions'] as List))
                              .map(
                                (r) =>
                                    contributionLabels[r['label']] ??
                                    'Emin değilim',
                              )
                              .toSet()
                              .join(' · '),
                        ),
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _act(() async {
                                  final photos = ContributionDraft.fromJson(
                                    Map<String, dynamic>.from(
                                      _rows[i]['document'],
                                    ),
                                  ).photos;
                                  final images = <String, ImageProvider>{};
                                  for (final p in photos) {
                                    images[p.fileKey] = MemoryImage(
                                      await widget.service.readPhoto(
                                        _rows[i]['id'] as String,
                                        p,
                                      ),
                                    );
                                  }
                                  if (!context.mounted) return;
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => atlasScaffold(
                                        appBar: AppBar(
                                          title: const Text('Fotoğraflarım'),
                                        ),
                                        body: PageBody(
                                          children: [
                                            for (final p
                                                in ContributionDraft.fromJson(
                                                  Map<String, dynamic>.from(
                                                    _rows[i]['document'],
                                                  ),
                                                ).photos)
                                              MarkedPhoto(
                                                photo: p,
                                                image: images[p.fileKey]!,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                          child: const Text('Fotoğrafları gör'),
                        ),
                        if (!widget.modern &&
                            widget.onReadFortune != null &&
                            ((_rows[i]['document'] as Map)['photos'] as List)
                                .isNotEmpty)
                          AtlasPrimaryButton(
                            onPressed: _busy
                                ? null
                                : () => _act(() => _openFortune(_rows[i])),
                            child: Text(_fortuneActionLabel(_rows[i])),
                          ),
                        _readPrevious(_rows[i]),
                        if (widget.canStart) ...[
                          OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => _act(() => widget.onEdit(_rows[i])),
                            key: ValueKey('record-edit-${_rows[i]['id']}'),
                            child: const Text('İşaretleri düzenle'),
                          ),
                          if ((_rows[i]['document'] as Map)['kind'] !=
                              'gallerySingle')
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => widget.onRepeat(
                                      _rows[i]['group_id'] as String,
                                    ),
                              child: const Text('Aynı fincanı tekrar çek'),
                            ),
                        ],
                        TextButton(
                          onPressed: _busy ? null : () => _remove(_rows[i]),
                          key: ValueKey('record-delete-${_rows[i]['id']}'),
                          child: const Text('Katkımı sil'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        );
}
