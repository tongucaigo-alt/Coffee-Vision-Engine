import '../atlas_page_layout.dart';
import '../umay_guide_catalog.dart';
import '../umay_guide_scope.dart';
import 'dart:io';
import '../photo_suitability.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../cropped_photo.dart';
import '../models.dart';
import '../atlas_design.dart';
import '../photo_view.dart';
import '../mvp/review_controller.dart';
import '../mvp/review_models.dart';
import 'ai_client.dart';
import 'coffee_cloud.dart';
import '../dream_stone_pages.dart';
import '../dream_stone_wallet.dart';
import 'ai_contract.dart';
import 'ai_runtime.dart';
import 'ai_bundled.dart';
import 'play_access_page.dart';
import 'narrative.dart';
import '../reading_note.dart';
import '../reading_speech.dart';
import 'fortune_personalization.dart';
import 'fortune_memory.dart';
import 'reading_identity.dart';
import 'content_reporting.dart';
import '../fortune_progress.dart';
import '../fortune_preparation.dart';
import '../opencv_traces.dart';
import '../trace_overlay.dart';

String _error(Object e) => e is AiFailure
    ? e.message
    : e is FormatException
    ? e.message
    : 'İşlem tamamlanamadı. Kayıtların korunuyor.';

class AiLabPage extends StatefulWidget {
  const AiLabPage({required this.runtime, super.key});
  final AiRuntime runtime;
  @override
  State<AiLabPage> createState() => _AiLabPageState();
}

class _AiLabPageState extends State<AiLabPage> {
  List<AiProfile> _profiles = [];
  String? _message;
  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final p = await widget.runtime.store.profiles();
      if (mounted) setState(() => _profiles = p);
    } catch (e) {
      if (mounted) setState(() => _message = _error(e));
    }
  }

  Future<void> _edit([AiProfile? old]) async {
    if (old != null && isBundledProfile(old)) return;
    final name = TextEditingController(text: old?.name ?? 'Atlas');
    final url = TextEditingController(text: old?.url ?? '');
    final model = TextEditingController(text: old?.model ?? 'atlas');
    final key = TextEditingController(
      text: old == null ? '' : await widget.runtime.key(old),
    );
    var provider = old?.provider ?? AiProvider.atlas,
        noThink = old?.noThink ?? true;
    var busy = false;
    AiCancellation? probe;
    String? message;
    var lastUrl = old?.url ?? '';
    final id = old?.id ?? const Uuid().v4();
    if (!mounted) return;
    await showAtlasDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          AiProfile profile() => AiProfile(
            id: id,
            name: name.text.trim(),
            url: url.text.trim().replaceFirst(RegExp(r'/$'), ''),
            model: model.text.trim(),
            provider: provider,
            noThink: noThink,
          );
          return AlertDialog(
            title: const Text('AI bağlantısı'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButton<AiProvider>(
                    value: provider,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(
                        value: AiProvider.atlas,
                        child: Text('Atlas servisi'),
                      ),
                      DropdownMenuItem(
                        value: AiProvider.direct,
                        child: Text('Kendi AI sunucum'),
                      ),
                    ],
                    onChanged: busy
                        ? null
                        : (v) => setLocal(() {
                            provider = v!;
                            key.clear();
                            model.text = v == AiProvider.atlas
                                ? 'atlas'
                                : 'qwen3-14b';
                          }),
                  ),
                  TextField(
                    controller: name,
                    enabled: !busy,
                    decoration: const InputDecoration(
                      labelText: 'Bağlantı adı',
                    ),
                  ),
                  TextField(
                    controller: url,
                    enabled: !busy,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: provider == AiProvider.atlas
                          ? 'HTTPS test adresi'
                          : 'API adresi (…/v1)',
                    ),
                    onChanged: (value) {
                      if (value != lastUrl) {
                        key.clear();
                        lastUrl = value;
                      }
                    },
                  ),
                  TextField(
                    controller: model,
                    enabled: !busy,
                    decoration: const InputDecoration(labelText: 'Model'),
                  ),
                  TextField(
                    controller: key,
                    enabled: !busy,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'Erişim anahtarı (gerekiyorsa)',
                    ),
                  ),
                  if (provider == AiProvider.direct)
                    CheckboxListTile(
                      value: noThink,
                      onChanged: busy
                          ? null
                          : (v) => setLocal(() => noThink = v!),
                      title: const Text('Qwen düşünmesiz talimatı (/no_think)'),
                    ),
                  const Text(
                    'Adres değişirse anahtarı yeniden gir. Yerel bağlantıda bilgisayarının IP adresini kullan; localhost telefonun kendisidir.',
                  ),
                  if (message != null) Text(message!),
                  if (busy) const LinearProgressIndicator(),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () async {
                            setLocal(() => busy = true);
                            try {
                              final list = await widget.runtime.client.models(
                                profile(),
                                key.text.trim(),
                              );
                              if (ctx.mounted) {
                                setLocal(
                                  () =>
                                      message = 'Modeller: ${list.join(', ')}',
                                );
                              }
                            } catch (e) {
                              if (ctx.mounted) {
                                setLocal(() => message = _error(e));
                              }
                            } finally {
                              if (ctx.mounted) setLocal(() => busy = false);
                            }
                          },
                    child: const Text(
                      'Bağlantıyı kontrol et / modelleri getir',
                    ),
                  ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () async {
                            setLocal(() {
                              busy = true;
                              probe = AiCancellation();
                              message = 'Yapay örnek veriyle üretim deneniyor…';
                            });
                            try {
                              final result = await widget.runtime.client.probe(
                                profile(),
                                key.text.trim(),
                                probe!,
                                (s) {
                                  if (ctx.mounted) setLocal(() => message = s);
                                },
                              );
                              if (ctx.mounted) {
                                setLocal(
                                  () => message =
                                      'Metin üretimi başarılı · ${result['durationMs']} ms. Gerçek fotoğraf veya gözlem kullanılmadı.',
                                );
                              }
                            } catch (e) {
                              if (ctx.mounted) {
                                setLocal(() => message = _error(e));
                              }
                            } finally {
                              if (ctx.mounted) {
                                setLocal(() {
                                  busy = false;
                                  probe = null;
                                });
                              }
                            }
                          },
                    child: const Text('Yapay örnekle üretimi dene'),
                  ),
                  if (probe != null)
                    TextButton(
                      onPressed: () => probe?.cancel(),
                      child: const Text('Testi iptal et'),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(ctx),
                child: const Text('Vazgeç'),
              ),
              AtlasPrimaryButton(
                onPressed: busy
                    ? null
                    : () async {
                        setLocal(() => busy = true);
                        try {
                          final p = profile();
                          if (p.name.isEmpty || p.model.isEmpty) {
                            throw const AiFailure('Ad ve model gir.');
                          }
                          await widget.runtime.saveProfile(p, key.text.trim());
                          if (ctx.mounted) Navigator.pop(ctx);
                        } catch (e) {
                          if (ctx.mounted) {
                            setLocal(() {
                              message = _error(e);
                              busy = false;
                            });
                          }
                        }
                      },
                child: const Text('Kaydet'),
              ),
            ],
          );
        },
      ),
    );
    // Dialog animations may still be using controllers for this frame.
    await probe?.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    name.dispose();
    url.dispose();
    model.dispose();
    key.dispose();
    await _reload();
  }

  @override
  Widget build(BuildContext context) => playTestEnabled
      ? PlayAccessPage(runtime: widget.runtime)
      : UmayGuideOnce(
          id: 'connection',
          steps: umayConnectionSteps,
          child: _buildConnections(context),
        );

  Widget _buildConnections(BuildContext context) => atlasScaffold(
    appBar: AppBar(title: const Text('AI Laboratuvarı · Test')),
    body: ListView(
      key: const ValueKey('connection-list'),
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Yalnız test ekibi için. Fotoğraflar gönderilmez; seçilen sunucuya metinsel gözlemler ve fiziksel özet iletilir.',
        ),
        if (_message != null) Text(_message!),
        for (final p in _profiles)
          ListTile(
            key: ValueKey('connection-profile-${p.id}'),
            title: Text(p.name),
            subtitle: Text(
              isBundledProfile(p)
                  ? '${p.model} · Hazır test bağlantısı\nİnternet bağlantısıyla kullanılır.'
                  : '${p.model}\n${p.url}',
            ),
            isThreeLine: true,
            trailing: isBundledProfile(p)
                ? const Icon(Icons.lock_outline)
                : null,
            onTap: isBundledProfile(p) ? null : () => _edit(p),
          ),
        AtlasPrimaryButton(
          key: const ValueKey('connection-add'),
          onPressed: () => _edit(),
          child: const Text('Bağlantı ekle'),
        ),
      ],
    ),
  );
}

class AiFortunePage extends StatefulWidget {
  const AiFortunePage({
    required this.runtime,
    required this.session,
    this.autoGenerate = false,
    this.simple = false,
    super.key,
  });
  final AiRuntime runtime;
  final ReviewSession session;
  final bool autoGenerate;
  final bool simple;
  @override
  State<AiFortunePage> createState() => _AiFortunePageState();
}

class _AiFortunePageState extends State<AiFortunePage> {
  late final ReviewController _controller;
  List<AiProfile> _profiles = [];
  List<Map<String, dynamic>> _results = [];
  String? _first, _second, _message;
  bool _generationPaused = false;
  Set<String> _stars = {};
  String _focus = 'general';
  bool _busy = false, _compare = false, _showScan = false;
  AiCancellation? _cancel;
  final _resultScroll = ScrollController();
  PhotoSuitabilityFailure? _photoFailure;
  bool _checkingPhotos = false;
  bool _generationCancelled = false;
  TraceSet _traces = TraceSet.empty;
  bool _traceLoadComplete = false;
  int _traceRun = 0;
  ReviewSession get session => _controller.session;
  bool _matchesRequest(Map result) =>
      resultReadingRequestKey(result) ==
      readingRequestKey(
        session.id,
        preparationSourceFingerprint(session),
        _focus,
      );
  ContributionPhoto _tracePhoto(ReviewPhoto review) =>
      ContributionPhoto.fromJson({
        ...review.photo.toJson(),
        'surface': review.surface.name,
        'displayCrop': review.visibleCrop.toJson(),
      });
  TraceSet get _visibleTraces {
    final answers = _results.where((r) => (r['answers'] as List).isNotEmpty);
    return answers.isEmpty ||
            answers.any(
              (r) =>
                  r['sourceFingerprint'] ==
                  preparationSourceFingerprint(session),
            )
        ? _traces
        : TraceSet.empty;
  }

  @override
  void initState() {
    super.initState();
    _controller = ReviewController(
      store: widget.runtime.reviews,
      session: widget.session,
    );
    _controller.addListener(_analysisProgress);
    _load().then((_) {
      if (mounted &&
          widget.autoGenerate &&
          _profiles.isNotEmpty &&
          !_results.any(
            (r) => r['state'] == 'completed' && _matchesRequest(r),
          )) {
        _act(_generate);
      } else if (mounted) {
        unawaited(_loadTraces());
        widget.runtime.preparation.finish();
      }
    });
  }

  void _analysisProgress() {
    if (session.currentInitialObservation != null) {
      widget.runtime.preparation.permitDisplay();
    }
    final id = _controller.activePhotoId;
    if (id != null) {
      final p = session.photos.firstWhere((p) => p.id == id);
      widget.runtime.progress.value = FortuneProgress(
        FortunePhase.analyzing,
        photoId: p.photo.localName,
      );
    }
  }

  @override
  void dispose() {
    _traceRun++;
    _generationCancelled = true;
    _resultScroll.dispose();
    unawaited(_cancel?.cancel());
    _controller.removeListener(_analysisProgress);
    unawaited(_controller.close());
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final snapshot = await widget.runtime.store.readingSnapshot(session.id);
      final profiles = CoffeeCloud.mobile
          ? [CoffeeCloud.mobileProfile]
          : snapshot.profiles;
      final focus = snapshot.focus;
      final stars = snapshot.stars;
      final results = snapshot.results;
      if (mounted) {
        setState(() {
          _focus = focus;
          _profiles = profiles;
          _stars = stars;
          _first ??= profiles.firstOrNull?.id;
          _results = results.reversed.toList();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _message = _error(e));
    }
  }

  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    final operationWatch = Stopwatch()..start();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } on PhotoSuitabilityFailure catch (e) {
      if (mounted) {
        setState(() {
          _photoFailure = e;
          _message = null;
        });
      }
    } catch (e) {
      final diagnostic = e is AiFailure
          ? e
          : AiFailure(
              'İşlem tamamlanamadı.',
              code: 'ai_failure',
              stage: 'preparing',
              durationMs: operationWatch.elapsedMilliseconds,
            );
      await widget.runtime.store
          .recordDiagnostic(
            diagnostic,
            widget.runtime.preparation.stageDurations,
          )
          .catchError((Object _) {});
      if (mounted) {
        setState(() {
          _message = _error(e);
          if (atlasGenerationPauseMessages.containsKey(diagnostic.code)) {
            _generationPaused = true;
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _showScan = false;
        });
        await WidgetsBinding.instance.endOfFrame;
        widget.runtime.preparation.finish();
      }
    }
  }

  Future<void> _checkServerAvailability() async {
    final profile = _profiles.firstWhere((p) => p.id == _first);
    final client = widget.runtime.shortFortuneClient ?? widget.runtime.client;
    await client.models(profile, await widget.runtime.key(profile));
    if (mounted) setState(() => _generationPaused = false);
  }

  Future<bool> _checkPhotos({bool retry = false}) async {
    if (mounted) setState(() => _checkingPhotos = true);
    try {
      final checker = PhotoSuitability(
        Directory(
          '${widget.runtime.bridge.source.directory.parent.path}/photo-suitability',
        ),
      );
      var next = session;
      for (final p in session.photos) {
        if (!mounted) return false;
        final assessment = await ensurePhotoSuitability(
          context,
          checker,
          widget.runtime.reviews.file(p.photo.localName),
          p.photo,
          retry: retry && _photoFailure?.photo.checksum == p.photo.checksum,
        );
        if (assessment == null) return false;
        if (jsonEncode(assessment) != jsonEncode(p.suitability)) {
          next = next.withPhoto(p.update(suitability: assessment));
        }
      }
      if (session.photos.length == 1 && !next.sameSampleDeclared) {
        next = next.next(sameSample: true);
      }
      if (!next.sameSampleDeclared && mounted) {
        final same = await FortunePreparationHost.presentInput(
          context,
          () => showAtlasDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Aynı fincan mı?'),
              content: const Text(
                'Fotoğraflar aynı fincana ve varsa ona ait tabağa mı ait?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Geri dön'),
                ),
                AtlasPrimaryButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Evet, devam et'),
                ),
              ],
            ),
          ),
        );
        if (same != true) return false;
        next = next.next(sameSample: true);
      }
      if (!identical(next, session)) {
        // Coalesce preparation into one revision regardless of photo count.
        await _controller.save(
          session.next(
            photos: next.photos,
            sameSample: next.sameSampleDeclared,
          ),
        );
      }
      return true;
    } finally {
      if (mounted) setState(() => _checkingPhotos = false);
    }
  }

  List<Offset> _symbolAnchors(ContributionPhoto photo) {
    for (final item in session.orderedPhotos) {
      if (item.photo.localName != photo.localName ||
          item.photo.checksum != photo.checksum) {
        continue;
      }
      final summary = item.analysis?['regionalSummary'];
      if (summary is! Map || summary['components'] is! List) {
        return const [];
      }
      return [
        for (final component in summary['components'] as List)
          if (component is Map &&
              component['x'] is num &&
              component['y'] is num)
            Offset(
              (component['x'] as num).toDouble(),
              (component['y'] as num).toDouble(),
            ),
      ];
    }
    return const [];
  }

  Future<void> _loadTraces({bool preparing = false}) async {
    if (!openCvTracesEnabled) return;
    _traceLoadComplete = false;
    final run = ++_traceRun;
    final snapshot = session;
    if (snapshot.currentInitialObservation == null && !preparing) return;
    final set = await widget.runtime.traces.loadSet(
      owner: snapshot.id,
      photos: snapshot.orderedPhotos.map(_tracePhoto).toList(),
      fileFor: (p) => widget.runtime.reviews.file(p.localName),
      isCancelled: () =>
          !mounted || run != _traceRun || (preparing && _generationCancelled),
      onUpdate: (value, photo) {
        if (!mounted ||
            run != _traceRun ||
            (preparing && _generationCancelled)) {
          return;
        }
        if (preparing) {
          widget.runtime.progress.value = FortuneProgress(
            FortunePhase.highlighting,
            photoId: photo.localName,
          );
          widget.runtime.preparation.updateTraces(value);
        }
        setState(() => _traces = value);
      },
    );
    if (mounted && run == _traceRun && !(preparing && _generationCancelled)) {
      setState(() {
        _traces = set;
        _traceLoadComplete = true;
      });
      if (preparing) {
        widget.runtime.preparation.updateTraces(set, complete: true);
      }
    }
  }

  Future<void> _generate() async {
    final operationWatch = Stopwatch()..start();
    final stages = <String, int>{};
    Future<T> measure<T>(String stage, Future<T> Function() action) async {
      final watch = Stopwatch()..start();
      try {
        return await action();
      } finally {
        stages[stage] = (stages[stage] ?? 0) + watch.elapsedMilliseconds;
      }
    }

    if (CoffeeCloud.mobile) {
      await CoffeeCloud.restore(
        widget.runtime.store,
        unfinishedSession: session.id,
      );
    }
    await measure('readingLoad', _load);
    // Simple reading actions reuse the saved answer. Explicit laboratory A/B
    // comparisons remain available and do not count the same request twice.
    if (widget.simple &&
        _results.any((r) => r['state'] == 'completed' && _matchesRequest(r))) {
      widget.runtime.preparation.finish();
      return;
    }
    _generationCancelled = false;
    final presentation = widget.runtime.preparation;
    if (presentation.cancelled && presentation.active) {
      throw const AiFailure('İşlem durduruldu; kaydın korunuyor.');
    }
    if (!await measure(
      'photoSuitability',
      () => _checkPhotos(retry: _photoFailure?.technical == true),
    )) {
      return;
    }
    _photoFailure = null;
    ReadingAccess? access;
    if (CoffeeCloud.enabled) {
      if (!mounted) return;
      access = await checkReadingAccess(
        context,
        DreamStoneScope.read(context),
        StoneReading.coffee,
        confirm: true,
      );
      if (!mounted || access == null) {
        presentation.finish();
        return;
      }
    }
    if (_generationCancelled ||
        (presentation.active && presentation.cancelled)) {
      throw const AiFailure('İşlem durduruldu; kaydın korunuyor.');
    }
    if (presentation.attached) {
      if (!presentation.active) {
        widget.runtime.progress.value = const FortuneProgress(
          FortunePhase.generating,
        );
      }
      presentation.begin(
        requireMarkedPhotos: openCvTracesEnabled,
        photos: session.orderedPhotos.map(_tracePhoto).toList(),
        imageFor: (p) => FileImage(widget.runtime.reviews.file(p.localName)),
        anchorsFor: _symbolAnchors,
        onCancel: () {
          _generationCancelled = true;
          if (_cancel != null) unawaited(_cancel!.cancel());
        },
      );
      await WidgetsBinding.instance.endOfFrame;
    }
    void checkCancelled() {
      if (_generationCancelled ||
          (presentation.active && presentation.cancelled)) {
        throw const AiFailure('İşlem durduruldu; kaydın korunuyor.');
      }
    }

    checkCancelled();
    if (!mounted) return;
    widget.runtime.progress.value = const FortuneProgress(
      FortunePhase.generating,
    );
    setState(() => _showScan = true);
    // Paint the preparation screen before beginning local analysis work.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (!await measure(
      'sourceValidation',
      () => widget.runtime.bridge.isCurrent(session),
    )) {
      throw const AiFailure(
        'Kaynak kayıt değişti. Ekranı kapatıp güncel kaydı aç.',
      );
    }
    final phaseWatch = Stopwatch()..start();
    if (session.currentInitialObservation != null) presentation.permitDisplay();
    final traceWork = measure('traces', () => _loadTraces(preparing: true));
    await _controller.analyze(
      enrich: true,
      isCancelled: () => _generationCancelled,
    );
    stages['localAnalysis'] = phaseWatch.elapsedMilliseconds;
    checkCancelled();
    if (!mounted) return;
    final preparation = session.preparedInput;
    if (preparation == null ||
        !session.ready ||
        session.currentInitialObservation == null) {
      throw const AiFailure('Önce incelemeyi tamamla.');
    }
    await traceWork;
    stages['preparationTotal'] = phaseWatch.elapsedMilliseconds;
    checkCancelled();
    if (!mounted) return;
    if (!await measure(
      'sourceValidation',
      () => widget.runtime.bridge.isCurrent(session),
    )) {
      throw const AiFailure('Kaynak kayıt değişti; işlem durduruldu.');
    }
    widget.runtime.progress.value = const FortuneProgress(
      FortunePhase.generating,
    );
    final contextWatch = Stopwatch()..start();
    final selected = [
      _profiles.firstWhere((p) => p.id == _first),
      if (_compare) _profiles.firstWhere((p) => p.id == _second),
    ];
    if (selected.length == 2 &&
        selected[0].url == selected[1].url &&
        selected[0].model == selected[1].model) {
      throw const AiFailure('Karşılaştırma için farklı iki model seç.');
    }
    final shortClient =
        selected.length == 1 &&
            (isBundledProfile(selected.single) ||
                selected.single.provider == AiProvider.atlas)
        ? widget.runtime.shortFortuneClient
        : null;
    final recent = await widget.runtime.store.recentSuccessfulResults();
    final focus = await widget.runtime.store.readingFocus(session.id);
    final readingKey = readingRequestKey(
      session.id,
      preparationSourceFingerprint(session),
      focus,
    );
    final retry = _results
        .where(
          (r) =>
              ['failed', 'cancelled', 'interrupted'].contains(r['state']) &&
              r['sourceFingerprint'] == preparationSourceFingerprint(session) &&
              [
                'atlas-fortune-context-v2',
                personalizedContextVersion,
                currentFortuneContextVersion,
                shortFortuneContextVersion,
              ].contains((r['context'] as Map?)?['version']) &&
              ((r['context'] as Map?)?['readingFocus'] ?? 'general') == focus &&
              (r['context'] as Map?)?['narrative'] != null,
        )
        .firstOrNull;
    final baseContext = validateAiContext(
      freezeNarrativeContext(
        Map<String, dynamic>.from(preparation['payload'] as Map),
        retry == null
            ? planNarrative(recent)
            : Map<String, dynamic>.from(
                (retry['context'] as Map)['narrative'] as Map,
              ),
      ),
    );
    final profile = await widget.runtime.readingProfile();
    checkCancelled();
    if (!mounted) return;
    var contextData = validateAiContext(
      personalizeFortuneContext(
        baseContext,
        readingIdentity: readingKey,
        profile: profile,
        readingFocus: focus,
        shortFortune: shortClient != null,
        previousContext: retry == null
            ? null
            : Map<String, dynamic>.from(retry['context'] as Map),
      ),
    );
    FortuneMemoryCandidate? memoryCandidate = await widget.runtime.store
        .prepareMemory(
          readingKey: readingKey,
          focus: focus,
          context: contextData,
        );
    if (memoryCandidate != null) {
      contextData = validateAiContext({
        ...contextData,
        'pastReadingExcerpt': memoryCandidate.excerpt,
      });
    }
    stages['context'] = contextWatch.elapsedMilliseconds;
    checkCancelled();
    if (!mounted) return;
    final snapshot = session;
    final cloud = selected.length == 1 && CoffeeCloud.uses(selected.first);
    final guest = cloud
        ? (await CoffeeCloud.client()).auth.currentUser!.id
        : null;
    final pending = cloud
        ? _results
              .where(
                (r) =>
                    r['cloudOwner'] == guest &&
                    r['readingRequestKey'] == readingKey &&
                    r['state'] == 'interrupted',
              )
              .firstOrNull
        : null;
    final result = <String, dynamic>{
      'version': 1,
      'id': pending?['id'] ?? const Uuid().v4(),
      if (cloud) 'cloudOwner': guest,
      'sessionId': session.id,
      'groupId': session.groupId,
      'sourceFingerprint': preparationSourceFingerprint(session),
      'readingRequestKey': readingKey,
      'context': storedFortuneContext(contextData),
      'createdAtUtc': DateTime.now().toUtc().toIso8601String(),
      'comparison': _compare,
      'answers': <Map<String, dynamic>>[],
      'state': 'running',
      'diagnostics': {
        'stageMs': {...presentation.stageDurations, ...stages},
      },
      'vote': null,
    };
    checkCancelled();
    _cancel = AiCancellation(stoneApproved: access == ReadingAccess.stone);
    await widget.runtime.store.saveResult(result);
    final generationBudget = AiGenerationBudget();
    try {
      for (final p in selected) {
        _cancel!.check();
        final effectiveProfile = shortClient != null && isBundledProfile(p)
            ? shortFortuneKimiProfile
            : p;
        final answer = await (shortClient ?? widget.runtime.client).generate(
          effectiveProfile,
          await widget.runtime.key(p),
          contextData,
          cancellation: _cancel!,
          requestId: cloud ? result['id'] as String : null,
          budget: generationBudget,
          maxAttempts: selected.length == 2 || CoffeeCloud.isMobile(p) ? 1 : 2,
          beforeRequest: () async {
            checkCancelled();
            if (await widget.runtime.store.readingFocus(session.id) != focus ||
                !await measure(
                  'sourceValidation',
                  () => widget.runtime.bridge.isCurrent(snapshot),
                )) {
              throw const AiFailure(
                'Fal konusu veya kayıt değişti; işlem durduruldu.',
              );
            }
            // Revalidate the actual files immediately before every request,
            // including retries. Preparation can outlive a photo or evidence.
            final checker = PhotoSuitability(
              Directory(
                '${widget.runtime.bridge.source.directory.parent.path}/photo-suitability',
              ),
            );
            for (final item in snapshot.photos) {
              final assessment = await checker.assess(
                widget.runtime.reviews.file(item.photo.localName),
                item.photo,
              );
              if (!suitabilityAccepted(assessment, item.photo)) {
                throw PhotoSuitabilityFailure(item.photo, assessment);
              }
            }
            checkCancelled();
            final candidate = memoryCandidate;
            if (candidate != null &&
                !await widget.runtime.store.memoryStillCurrent(
                  readingKey,
                  candidate,
                )) {
              throw const AiFailure(
                'Geçmiş fal kaynağı değişti. Yeniden deneyebilirsin.',
              );
            }
          },
          onProgress: (p) => widget.runtime.progress.value = p,
          onStage: (stage, elapsed) =>
              stages[stage] = (stages[stage] ?? 0) + elapsed,
          previousTexts: [
            for (final r in recent)
              for (final a in r['answers'] as List) a['text'] as String,
          ],
          onStatus: (s) {
            if (mounted) setState(() => _message = s);
          },
        );
        _cancel!.check();
        checkCancelled();
        if (!mounted ||
            !await measure(
              'sourceValidation',
              () => widget.runtime.bridge.isCurrent(snapshot),
            ) ||
            await widget.runtime.store.readingFocus(session.id) != focus) {
          throw const AiFailure(
            'Kayıt değişti; bu yanıt güncel fal olarak gösterilmedi.',
          );
        }
        (result['answers'] as List).add({
          ...answer,
          'profileId': p.id,
          'profileUrl': p.url,
          'profileName': p.name,
        });
        await widget.runtime.store.saveResult(result);
      }
      final answers = result['answers'] as List;
      if (answers.length == 2 &&
          (answers[0]['promptHash'] != answers[1]['promptHash'] ||
              answers[0]['noThink'] != answers[1]['noThink'])) {
        throw const AiFailure(
          'Karşılaştırma talimatları eşleşmiyor. İki bağlantının düşünme ayarlarını eşitle.',
        );
      }
      answers.shuffle(Random.secure());
      result['state'] = 'completed';
      result['notePromptSeen'] = false;
      result['diagnostics'] = {
        'code': 'completed',
        'stageMs': {...presentation.stageDurations, ...stages},
        'durationMs': phaseWatch.elapsedMilliseconds,
        'operationMs': operationWatch.elapsedMilliseconds,
      };
      widget.runtime.progress.value = const FortuneProgress(
        FortunePhase.completed,
      );
    } catch (error) {
      result['diagnostics'] = {
        'stageMs': {...presentation.stageDurations, ...stages},
        if (error is AiFailure) ...error.diagnostics,
        if (error is! AiFailure) 'code': 'generation_unknown',
      };
      result['state'] = _cancel!.cancelled ? 'cancelled' : 'failed';
      widget.runtime.progress.value = FortuneProgress(
        _cancel!.cancelled ? FortunePhase.cancelled : FortunePhase.failed,
      );
      rethrow;
    } finally {
      if (!await widget.runtime.store.isDeleted(session.id)) {
        await widget.runtime.store.saveResult(
          result,
          memoryCandidate: memoryCandidate,
        );
      }
      _cancel = null;
      if (mounted) await _load();
    }
    if (mounted) setState(() => _message = 'Fal telefona kaydedildi.');
  }

  Future<void> _vote(Map<String, dynamic> result, String vote) async {
    final next = {...result, 'vote': vote};
    await widget.runtime.store.saveResult(next);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final hasAnswers = _results.any((r) => (r['answers'] as List).isNotEmpty);
    return UmayGuideOnce(
      id: 'coffee-reading',
      steps: umayCoffeeReadingSteps,
      ready: hasAnswers && !_busy && !widget.runtime.preparation.active,
      child: _buildFortune(context),
    );
  }

  Widget _buildFortune(BuildContext context) {
    final modern =
        Theme.of(context).textTheme.bodyMedium?.fontFamily ==
        'Plus Jakarta Sans';
    final hasAnswers = _results.any((r) => (r['answers'] as List).isNotEmpty);
    final currentComplete = _results.any(
      (r) => r['state'] == 'completed' && _matchesRequest(r),
    );
    final prepared = session.preparedInput;
    final eligible =
        session.photos.any((p) => p.surface == ReviewSurface.cup) &&
        ['ready', 'partial'].contains(prepared?['status']);
    return ListenableBuilder(
      listenable: widget.runtime.preparation,
      builder: (context, _) => PopScope(
        canPop: !_busy && !widget.runtime.preparation.active,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            _generationCancelled = true;
            widget.runtime.preparation.cancel();
          }
        },
        child: atlasScaffold(
          appBar: AppBar(
            toolbarHeight: widget.simple
                ? 56 *
                      (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(
                        1.0,
                        2.0,
                      )
                : null,
            title: Text(modern ? 'Fincanının Hikâyesi' : 'Fal denemesi'),
            actions: [
              if (!widget.simple)
                IconButton(
                  tooltip: 'AI Laboratuvarı',
                  icon: const Icon(Icons.settings),
                  onPressed: _busy
                      ? null
                      : () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  AiLabPage(runtime: widget.runtime),
                            ),
                          );
                          await _load();
                        },
                ),
            ],
          ),
          body: _busy && _showScan && !widget.runtime.preparation.attached
              ? ValueListenableBuilder<FortuneProgress>(
                  valueListenable: widget.runtime.progress,
                  builder: (_, progress, _) => FortuneScan(
                    progress: progress,
                    showDecorativeSymbols: true,
                    symbolAnchorsFor: _symbolAnchors,
                    photos: session.orderedPhotos
                        .map(_tracePhoto)
                        .where(
                          (p) => _traces.selected.any(
                            (t) => t.photoIndex == _traces.indexOf(p),
                          ),
                        )
                        .toList(),
                    noTracesMessage:
                        _traceLoadComplete && _traces.selected.isEmpty,
                    traces: _traces,
                    imageFor: (p) =>
                        FileImage(widget.runtime.reviews.file(p.localName)),
                    onCancel: _cancel == null
                        ? null
                        : () {
                            widget.runtime.progress.value =
                                const FortuneProgress(FortunePhase.cancelled);
                            unawaited(_cancel!.cancel());
                          },
                  ),
                )
              : ListView(
                  controller: _resultScroll,
                  padding: EdgeInsets.fromLTRB(
                    20,
                    20,
                    20,
                    32 + MediaQuery.viewPaddingOf(context).bottom,
                  ),
                  children: [
                    if (_checkingPhotos)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Semantics(
                          liveRegion: true,
                          child: const Text('Fotoğraflar kontrol ediliyor…'),
                        ),
                      ),
                    if (_photoFailure != null)
                      PhotoSuitabilityRecovery(
                        failure: _photoFailure!,
                        onReviewPhotos: _busy
                            ? null
                            : () {
                                Navigator.maybePop(context);
                              },
                        onRetry: _busy
                            ? null
                            : () => _act(() async {
                                await _checkPhotos(retry: true);
                                if (mounted) {
                                  setState(() => _photoFailure = null);
                                }
                              }),
                      ),
                    if (_message != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(_message!),
                        ),
                      ),
                    if (modern) ...[
                      SizedBox(
                        height:
                            80 +
                            44 *
                                (MediaQuery.textScalerOf(context).scale(16) /
                                    16),
                        child: LayoutBuilder(
                          builder: (context, constraints) => Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(
                              session.orderedPhotos.length,
                              (i) {
                                final p = session.orderedPhotos[i];
                                return SizedBox(
                                  width: min(
                                    148.0,
                                    constraints.maxWidth /
                                        session.orderedPhotos.length,
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      right:
                                          i == session.orderedPhotos.length - 1
                                          ? 0
                                          : 4,
                                    ),
                                    child: InkWell(
                                      onTap: () => showAtlasDialog<void>(
                                        context: context,
                                        builder: (ctx) => Dialog(
                                          child: Padding(
                                            padding: const EdgeInsets.all(16),
                                            child: SingleChildScrollView(
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(p.title),
                                                  TracePhotoViewer(
                                                    photo: _tracePhoto(p),
                                                    image: FileImage(
                                                      widget.runtime.reviews
                                                          .file(
                                                            p.photo.localName,
                                                          ),
                                                    ),
                                                    set: _visibleTraces,
                                                  ),
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(ctx),
                                                    child: const Text('Kapat'),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      child: Column(
                                        children: [
                                          SizedBox(
                                            height: 70,
                                            child: TracePhoto(
                                              photo: _tracePhoto(p),
                                              image: FileImage(
                                                widget.runtime.reviews.file(
                                                  p.photo.localName,
                                                ),
                                              ),
                                              set: _visibleTraces,
                                            ),
                                          ),
                                          Expanded(
                                            child: Text(
                                              p.title,
                                              textAlign: TextAlign.center,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 16,
                                                height: 1.4,
                                                color: atlasCoffee,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (hasAnswers && !widget.simple) ..._fortuneWidgets(),
                    ],
                    if (widget.simple && hasAnswers) ..._fortuneWidgets(),
                    if (widget.simple) ...[
                      if (!currentComplete && _generationPaused)
                        AtlasPrimaryButton(
                          onPressed: _busy
                              ? null
                              : () => _act(_checkServerAvailability),
                          child: const Text('Sunucu durumunu kontrol et'),
                        )
                      else if (!currentComplete)
                        AtlasPrimaryButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  if (_profiles.isEmpty) {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            AiLabPage(runtime: widget.runtime),
                                      ),
                                    );
                                    await _load();
                                  } else {
                                    await _act(_generate);
                                  }
                                },
                          child: Text(
                            _profiles.isEmpty
                                ? 'Fal bağlantısını ayarla'
                                : _message != null
                                ? 'Yeniden Dene'
                                : 'Fal Oluştur',
                          ),
                        ),
                    ],
                    if (!widget.simple)
                      ExpansionTile(
                        key: ValueKey('fortune-controls-$hasAnswers'),
                        initiallyExpanded: !modern || !hasAnswers,
                        title: Text(
                          hasAnswers
                              ? 'Yeni Fal ve İnceleme Ayarları'
                              : 'Falını Hazırla',
                        ),
                        children: [
                          const Text(
                            'Önce kendi gözlemlerin kaydedilir. Fotoğrafların telefonda kalır; fal için yalnızca metinsel özet gönderilir.',
                          ),
                          if (session.id.startsWith('linked-'))
                            const Text(
                              'Fotoğraf ve işaretleri değiştirmek için Kayıtlarım ekranını kullan.',
                            ),
                          ExpansionTile(
                            title: const Text('Fotoğraflar ve Yerel İnceleme'),
                            initiallyExpanded:
                                !modern || !session.ready || prepared == null,
                            children: [
                              for (final p in session.orderedPhotos) ...[
                                const SizedBox(height: 12),
                                SizedBox(
                                  height: 160,
                                  child: Center(
                                    child: CroppedPhoto(
                                      image: FileImage(
                                        widget.runtime.reviews.file(
                                          p.photo.localName,
                                        ),
                                      ),
                                      photoWidth: p.photo.width,
                                      photoHeight: p.photo.height,
                                      crop: p.visibleCrop,
                                    ),
                                  ),
                                ),
                                if (p.photo.regions.isNotEmpty)
                                  ExpansionTile(
                                    title: Text(
                                      'İşaretleri gör · ${p.photo.regions.length}',
                                    ),
                                    children: [
                                      MarkedPhoto(
                                        photo: p.photo,
                                        image: FileImage(
                                          widget.runtime.reviews.file(
                                            p.photo.localName,
                                          ),
                                        ),
                                        displayCrop: p.visibleCrop,
                                      ),
                                    ],
                                  ),
                                CheckboxListTile(
                                  value: p.usableConfirmedAtUtc != null,
                                  title: Text(
                                    '${p.title}: telve kullanılabilir biçimde görünüyor',
                                  ),
                                  onChanged:
                                      _busy || p.usableConfirmedAtUtc != null
                                      ? null
                                      : (v) => _act(
                                          () => _controller.save(
                                            session.withPhoto(
                                              p.update(
                                                confirmedAt: DateTime.now()
                                                    .toUtc()
                                                    .toIso8601String(),
                                              ),
                                            ),
                                          ),
                                        ),
                                ),
                                if (p.failed)
                                  TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _act(
                                            () => _controller.analyze(
                                              retryPhotoId: p.id,
                                            ),
                                          ),
                                    child: const Text(
                                      'Bu fotoğrafın analizini yeniden dene',
                                    ),
                                  ),
                              ],
                              CheckboxListTile(
                                value: session.sameSampleDeclared,
                                title: const Text(
                                  'Fotoğraflar aynı fincan / telve grubuna ait.',
                                ),
                                onChanged: _busy
                                    ? null
                                    : (v) => _act(
                                        () => _controller.save(
                                          session.next(sameSample: v),
                                        ),
                                      ),
                              ),
                              AtlasPrimaryButton(
                                onPressed: _busy || !session.ready
                                    ? null
                                    : () => _act(() => _controller.analyze()),
                                child: const Text('Yerel incelemeyi tamamla'),
                              ),
                            ],
                          ),
                          Text(
                            prepared == null
                                ? 'Analiz bekliyor'
                                : switch (prepared['status']) {
                                    'ready' => 'Metin hazır',
                                    'partial' => 'Metin hazır · kısmi analiz',
                                    'empty' =>
                                      'Kullanılabilir gözlem veya bulgu yok',
                                    _ => 'Analiz bekliyor',
                                  },
                          ),
                          const Divider(),
                          if (_profiles.isEmpty)
                            const Text(
                              'Önce sağ üstteki AI Laboratuvarından bağlantı ekle.',
                            ),
                          if (_profiles.isNotEmpty)
                            DropdownButton<String>(
                              value: _profiles.any((p) => p.id == _first)
                                  ? _first
                                  : null,
                              isExpanded: true,
                              hint: const Text('AI seç'),
                              items: [
                                for (final p in _profiles)
                                  DropdownMenuItem(
                                    value: p.id,
                                    child: Text('${p.name} · ${p.model}'),
                                  ),
                              ],
                              onChanged: _busy
                                  ? null
                                  : (v) => setState(() {
                                      _first = v;
                                      if (_second == v) _second = null;
                                    }),
                            ),
                          SwitchListTile(
                            value: _compare,
                            title: const Text('İki AI’yı kör karşılaştır'),
                            onChanged: _busy || _profiles.length < 2
                                ? null
                                : (v) => setState(() => _compare = v),
                          ),
                          if (_compare)
                            DropdownButton<String>(
                              value: _second,
                              isExpanded: true,
                              hint: const Text('İkinci AI'),
                              items: [
                                for (final p in _profiles.where(
                                  (p) => p.id != _first,
                                ))
                                  DropdownMenuItem(
                                    value: p.id,
                                    child: Text('${p.name} · ${p.model}'),
                                  ),
                              ],
                              onChanged: _busy
                                  ? null
                                  : (v) => setState(() => _second = v),
                            ),
                          for (final p in _profiles.where(
                            (p) =>
                                p.id == _first || (_compare && p.id == _second),
                          ))
                            Text('Metin gönderilecek: ${p.url}'),
                          AtlasPrimaryButton(
                            onPressed:
                                _busy ||
                                    !eligible ||
                                    _first == null ||
                                    (_compare &&
                                        (_second == null || _second == _first))
                                ? null
                                : () => _act(_generate),
                            child: Text(
                              _compare ? 'A/B fal oluştur' : 'Fal oluştur',
                            ),
                          ),
                          if (_busy) ...[
                            const LinearProgressIndicator(),
                            if (_cancel != null)
                              TextButton(
                                onPressed: () => _cancel?.cancel(),
                                child: const Text('İptal et'),
                              ),
                          ],

                          if (prepared != null)
                            ExpansionTile(
                              title: const Text(
                                'Gönderilecek metin · teknik ayrıntılar',
                              ),
                              children: [
                                SelectableText(
                                  const JsonEncoder.withIndent(
                                    '  ',
                                  ).convert(prepared['payload']),
                                ),
                              ],
                            ),
                          if (_results.any((r) => r['state'] == 'interrupted'))
                            const Text(
                              'Önceki deneme uygulama kapanınca kesildi. Sunucu hâlâ çalışıyorsa işin bitmesini bekleyip yeniden deneyebilirsin.',
                            ),
                        ],
                      ),
                    if (!modern) ..._fortuneWidgets(),
                  ],
                ),
        ),
      ),
    );
  }

  List<Widget> _fortuneWidgets() => [
    for (final result in _results.where(
      (r) => (r['answers'] as List).isNotEmpty,
    )) ...[
      const Divider(height: 32, color: atlasBorder),
      Text(
        _matchesRequest(result) ? 'Kayıtlı fal' : 'Önceki kayda ait fal',
        style: const TextStyle(
          fontFamily: 'Literata',
          fontSize: 22,
          height: 1.4,
        ),
      ),
      if (result['state'] == 'completed')
        OutlinedButton.icon(
          key: ValueKey('fortune-star-${result['id']}'),
          onPressed: _busy
              ? null
              : () => _act(() async {
                  await widget.runtime.store.setStarred(
                    result['id'] as String,
                    !_stars.contains(result['id']),
                  );
                  await _load();
                }),
          icon: Icon(
            _stars.contains(result['id']) ? Icons.star : Icons.star_border,
          ),
          label: Text(
            '${_stars.contains(result['id']) ? 'Yıldızı Kaldır' : 'Falı Yıldızla'} · ${_stars.length}/20',
          ),
        ),
      if (result['state'] != 'completed')
        const Text('Deneme tamamlanamadı. Başarılı yanıt aşağıda korundu.'),
      for (var i = 0; i < (result['answers'] as List).length; i++) ...[
        Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 12),
          child: Text(
            result['comparison'] == true
                ? 'Yanıt ${i == 0 ? 'A' : 'B'}'
                : 'Falın',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: atlasSageInk,
            ),
          ),
        ),
        FortuneStory(
          key: ValueKey('fortune-story-${result['id']}-$i'),
          text: result['answers'][i]['text'] as String,
          hasSymbols: ((result['context'] as Map)['photos'] as List).any(
            (p) => (p['userObservations'] as List).isNotEmpty,
          ),
        ),
        ReadingSpeechButton(result['answers'][i]['text'] as String),
        ContentReportButton(
          runtime: widget.runtime,
          sessionId: session.id,
          contentId: '${result['id']}|$i',
          text: result['answers'][i]['text'] as String,
          enabled: !_busy,
        ),
        if (!widget.simple &&
            (result['comparison'] != true || result['vote'] != null))
          ExpansionTile(
            title: const Text('Model ve teknik bilgiler'),
            children: [
              Text(
                '${result['answers'][i]['model']} · ${result['answers'][i]['durationMs']} ms',
              ),
            ],
          ),
        const SizedBox(height: 16),
      ],
      if (result['comparison'] == true &&
          result['state'] == 'completed' &&
          result['vote'] == null)
        Wrap(
          spacing: 8,
          children: [
            for (final choice in ['A', 'B', 'Eşit', 'İkisi de uygun değil'])
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _act(() => _vote(result, choice)),
                child: Text(choice),
              ),
          ],
        ),
      if (result['vote'] != null) Text('Tercihin: ${result['vote']}'),
      if (result['state'] == 'completed')
        ReadingNote(
          key: ValueKey('fortune-note-${result['id']}'),
          note: result['personalNote'] as String? ?? '',
          promptPending: result['notePromptSeen'] == false,
          onPromptSeen: () =>
              widget.runtime.store.markNotePromptSeen(result['id'] as String),
          save: (text) =>
              widget.runtime.store.saveNote(result['id'] as String, text),
          onSaved: _load,
          manageStars: () => manageNoteStars(
            context,
            load: () async {
              final data = await widget.runtime.store.read();
              final ids = Set<String>.from(
                data['starredResultIds'] as List? ?? [],
              );
              return [
                for (final row in (data['results'] as List).cast<Map>())
                  if (ids.contains(row['id']))
                    (
                      id: row['id'] as String,
                      label: 'Kahve · ${row['createdAtUtc'] ?? ''}',
                    ),
              ];
            },
            remove: (id) => widget.runtime.store.setStarred(id, false),
          ),
        ),
    ],
  ];
}
