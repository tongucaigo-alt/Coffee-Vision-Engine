import 'dart:async';
import '../dream_stone_pages.dart';
import 'umay_moon_guides.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../atlas_button_artwork.dart';
import '../atlas_design.dart';
import '../atlas_page_layout.dart';
import '../user_profile_store.dart';
export 'moon_intuition_page.dart' show IntuitionGamePage;
import 'lantern_lake_scene.dart';
import 'moon_date_format.dart';
import 'wish_store.dart';
import 'zodiac_stories.dart';

class WishLanternPage extends StatefulWidget {
  const WishLanternPage({required this.store, super.key});
  final WishStore store;
  @override
  State<WishLanternPage> createState() => _WishLanternPageState();
}

class _WishLanternPageState extends State<WishLanternPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _text = TextEditingController();
  final _wishFocus = FocusNode();
  final _scroll = ScrollController();
  // Keep the water clock alive when the closing layout anchors its footer.
  final _lakeKey = GlobalKey();
  late final _release = WishRelease(widget.store);
  late final _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 15),
  );
  bool _save = false, _busy = false, _released = false;
  String? _error;
  bool _foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncJourney();
  }

  void _syncJourney() {
    if (!_released) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _drift.stop();
      _drift.value = 1;
      return;
    }
    final visible =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled;
    if (_foreground && visible) {
      if (!_drift.isAnimating && !_drift.isCompleted) _drift.forward();
    } else {
      _drift.stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncJourney();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _text.dispose();
    _wishFocus.dispose();
    _scroll.dispose();
    _drift.dispose();
    super.dispose();
  }

  Future<void> _letGo() async {
    if (_busy || _released || _text.text.trim().isEmpty) return;
    final restoreEditorFocus = _wishFocus.hasFocus;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final released = await _release.release(_text.text, save: _save);
      if (!mounted || !released) return;
      // Erase the volatile wish once it has been released, even while animating.
      _text.clear();
      setState(() => _released = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
      });
      _syncJourney();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Dileğin kaydedilemedi. Yazdıkların burada; yeniden deneyebilirsin.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_error != null && restoreEditorFocus) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_released) _wishFocus.requestFocus();
          });
        }
      }
    }
  }

  Widget _bodyFrame(BoxConstraints viewport, Widget content) {
    if (!_released) return content;
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: math.max(0, viewport.maxHeight - 40),
      ),
      child: IntrinsicHeight(child: content),
    );
  }

  double _lakeHeight(BoxConstraints viewport) {
    // Keep the bottom-aligned artwork near square or wider so the larger
    // closing view stays on the lake and does not crop through the face.
    final frameWidth = viewport.maxWidth - 40;
    final waterCropLimit = (frameWidth * 1.03).clamp(200.0, 360.0);
    final heightLimit = _released
        ? waterCropLimit
        : math.min(300.0, waterCropLimit);
    return (viewport.maxHeight * (_released ? .53 : .38)).clamp(
      200.0,
      heightLimit,
    );
  }

  @override
  Widget build(BuildContext context) => MoonGuide(
    id: 'moon-wish',
    ready: !_busy && !_released && _error == null,
    child: Scaffold(
      appBar: AppBar(title: const Text('Dilek Feneri')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) => SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.all(20),
            child: _bodyFrame(
              viewport,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TweenAnimationBuilder<double>(
                    key: _lakeKey,
                    tween: Tween<double>(end: _lakeHeight(viewport)),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 400),
                    curve: Curves.easeInOut,
                    builder: (context, height, _) => LanternLakeScene(
                      journey: _drift,
                      released: _released,
                      lit: _released || _text.text.trim().isNotEmpty,
                      height: height,
                    ),
                  ),
                  SizedBox(height: _released ? 16 : 20),
                  if (_released) ...[
                    FadeTransition(
                      opacity: _drift.drive(
                        CurveTween(
                          curve: const Interval(
                            .08,
                            .34,
                            curve: Curves.easeInOut,
                          ),
                        ),
                      ),
                      alwaysIncludeSemantics: true,
                      child: Semantics(
                        liveRegion: true,
                        child: const Text(
                          'Bir dilek, küçük bir ışık…',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Literata',
                            fontSize: 24,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Biraz burada kalabilir ya da dilediğinde dönebilirsin.',
                      textAlign: TextAlign.center,
                    ),
                  ] else ...[
                    const Text(
                      'İçinden geçen bir dileği göle bırak.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const ValueKey('wish-text'),
                      controller: _text,
                      focusNode: _wishFocus,
                      enabled: !_busy,
                      minLines: 3,
                      maxLines: 6,
                      maxLength: 4000,
                      buildCounter:
                          (
                            context, {
                            required currentLength,
                            required isFocused,
                            maxLength,
                          }) => currentLength < 3500
                          ? null
                          : Text(
                              '$currentLength / $maxLength',
                              semanticsLabel:
                                  '${maxLength! - currentLength} karakter kaldı',
                            ),
                      enableIMEPersonalizedLearning: false,
                      decoration: const InputDecoration(labelText: 'Dileğim'),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      key: const ValueKey('wish-save-choice'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Dileğimi defterime kaydet'),
                      value: _save,
                      controlAffinity: ListTileControlAffinity.leading,
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _save = value ?? false),
                    ),
                    const Text(
                      'Yalnız seçersen bu telefondaki defterine kaydolur.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: atlasMuted, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    if (_error != null) AtlasNotice(_error!),
                    AtlasPrimaryButton(
                      key: const ValueKey('wish-release'),
                      onPressed: _busy || _text.text.trim().isEmpty
                          ? null
                          : _letGo,
                      child: Text(
                        _busy ? 'Kaydediliyor…' : 'Feneri göle bırak',
                        style: _busy || _text.text.trim().isEmpty
                            ? const TextStyle(color: atlasCoffee)
                            : null,
                      ),
                    ),
                  ],
                  SizedBox(height: _released ? 24 : 20),
                  if (_released) const Spacer(),
                  AtlasActionWidth(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.auto_stories_outlined),
                      key: const ValueKey('wish-journal-open'),
                      label: const Text('Dileklerim'),
                      onPressed: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => WishJournalPage(store: widget.store),
                        ),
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
}

class WishJournalPage extends StatefulWidget {
  const WishJournalPage({required this.store, super.key});
  final WishStore store;
  @override
  State<WishJournalPage> createState() => _WishJournalPageState();
}

class _WishJournalPageState extends State<WishJournalPage> {
  List<WishEntry>? _entries;
  DateTime? _date;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final entries = await widget.store.entries();
      if (mounted) {
        setState(() {
          _entries = entries;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Dilek defteri açılamadı. Kayıtların silinmedi.',
        );
      }
    }
  }

  Future<void> _open(WishEntry entry) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _WishReadPage(store: widget.store, entry: entry),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _entries
        ?.where((e) => _date == null || DateUtils.isSameDay(e.date, _date))
        .toList();
    return MoonGuide(
      id: 'moon-wish-journal',
      ready: _entries != null && _error == null,
      child: Scaffold(
        appBar: AppBar(title: const Text('Dileklerim')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              OutlinedButton.icon(
                key: const ValueKey('wish-filter-date'),
                icon: const Icon(Icons.calendar_month),
                label: Text(
                  _date == null ? 'Takvimden gün seç' : moonLongDate(_date!),
                ),
                onPressed: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: _date ?? DateTime.now(),
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2200),
                    helpText: 'Dileklerini görmek istediğin günü seç',
                    cancelText: 'Vazgeç',
                    confirmText: 'Seç',
                  );
                  if (mounted && date != null) setState(() => _date = date);
                },
              ),
              if (_date != null)
                TextButton(
                  onPressed: () => setState(() => _date = null),
                  child: const Text('Tüm günler'),
                ),
              const SizedBox(height: 16),
              if (_error != null) ...[
                AtlasNotice(_error!),
                TextButton(onPressed: _load, child: const Text('Yeniden dene')),
              ] else if (rows == null)
                const Center(child: CircularProgressIndicator())
              else if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Column(
                    children: [
                      Icon(
                        Icons.auto_stories_outlined,
                        size: 32,
                        color: atlasCopperInk,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'Bu seçimde kayıtlı dileğin yok.',
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Saklamak istediğin dilekler burada birikir.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: atlasMuted),
                      ),
                    ],
                  ),
                )
              else
                for (final entry in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      key: ValueKey('wish-entry-${entry.id}'),
                      child: ListTile(
                        title: Text(
                          entry.text,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(moonShortDate(entry.date)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(entry),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WishReadPage extends StatefulWidget {
  const _WishReadPage({required this.store, required this.entry});
  final WishStore store;
  final WishEntry entry;
  @override
  State<_WishReadPage> createState() => _WishReadPageState();
}

class _WishReadPageState extends State<_WishReadPage> {
  bool _busy = false;
  String? _error;
  Future<void> _delete() async {
    if (_busy) return;
    final confirmed = await showUmayPrompt(
      context,
      message: 'Dileği sil?\nBu dilek defterinden silinecek.',
      dismiss: 'Vazgeç',
      accept: 'Sil',
    );
    if (!mounted || confirmed != true || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.store.delete(widget.entry.id);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Dileğin silinemedi. Yeniden deneyebilirsin.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => MoonGuide(
    id: 'moon-wish-reading',
    ready: !_busy && _error == null,
    child: Scaffold(
      appBar: AppBar(title: const Text('Dileğim')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              moonLongDate(widget.entry.date),
              style: const TextStyle(color: atlasMuted),
            ),
            const SizedBox(height: 16),
            SelectableText(
              widget.entry.text,
              key: const ValueKey('wish-reading'),
            ),
            const SizedBox(height: 24),
            if (_error != null) AtlasNotice(_error!),
            OutlinedButton.icon(
              key: const ValueKey('wish-delete'),
              onPressed: _busy ? null : _delete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Dileği sil'),
            ),
          ],
        ),
      ),
    ),
  );
}

class ZodiacHarmonyPage extends StatefulWidget {
  const ZodiacHarmonyPage({super.key});
  @override
  State<ZodiacHarmonyPage> createState() => _ZodiacHarmonyPageState();
}

class _ZodiacHarmonyPageState extends State<ZodiacHarmonyPage> {
  ZodiacSign? _first, _second;
  StoryKind _kind = StoryKind.relationship;
  late Future<ZodiacStories> _stories;
  bool _storiesReady = false;
  Future<ZodiacStories> _loadStories() {
    _storiesReady = false;
    final future = ZodiacStories.load();
    unawaited(
      future.then<void>((_) {
        if (mounted) setState(() => _storiesReady = true);
      }, onError: (Object _, StackTrace _) {}),
    );
    return future;
  }

  @override
  void initState() {
    super.initState();
    _stories = _loadStories();
  }

  String _pickerLabel(bool first) => first ? 'İlk burç' : 'İkinci burç';

  Future<void> _chooseSign({required bool first}) async {
    final label = _pickerLabel(first);
    final selected = first ? _first : _second;
    final choice = await showAtlasBottomSheet<ZodiacSign>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: .75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Text(
                label,
                style: const TextStyle(fontFamily: 'Literata', fontSize: 22),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                children: [
                  for (final sign in ZodiacSign.values)
                    ListTile(
                      key: ValueKey('harmony-choice-${sign.name}'),
                      title: Text(sign.label),
                      selected: sign == selected,
                      selectedColor: atlasCoffee,
                      trailing: sign == selected
                          ? const Icon(Icons.check, color: atlasSageInk)
                          : null,
                      onTap: () => Navigator.pop(sheetContext, sign),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null || choice == selected) return;
    setState(() {
      if (first) {
        _first = choice;
      } else {
        _second = choice;
      }
    });
  }

  Widget _picker({required bool first}) {
    final label = _pickerLabel(first);
    final caption = (first ? _first : _second)?.label ?? 'Burç seç';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: atlasMuted, fontSize: 13),
        ),
        const SizedBox(height: 4),
        OutlinedButton(
          key: ValueKey(label),
          onPressed: () => _chooseSign(first: first),
          child: Semantics(
            label: '$label, $caption',
            excludeSemantics: true,
            child: Text(caption),
          ),
        ),
      ],
    );
  }

  Widget _kindSelector() => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
      if (scale > 1.3 || box.maxWidth < 260) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final kind in StoryKind.values)
              Semantics(
                selected: _kind == kind,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: _kind == kind ? atlasCoffee : null,
                    foregroundColor: _kind == kind ? atlasCream : atlasCoffee,
                  ),
                  onPressed: () => setState(() => _kind = kind),
                  child: Text(
                    kind == StoryKind.relationship ? 'İlişki' : 'Arkadaşlık',
                  ),
                ),
              ),
          ],
        );
      }
      return AtlasJoinedSelector(
        selectedIndex: _kind.index,
        child: SegmentedButton<StoryKind>(
          key: const ValueKey('harmony-kind-tabs'),
          showSelectedIcon: false,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(
              EdgeInsets.fromLTRB(0, 6, 0, 12),
            ),
            minimumSize: const WidgetStatePropertyAll(Size(48, 58)),
            alignment: Alignment.center,
            backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            side: const WidgetStatePropertyAll(BorderSide.none),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? atlasCream
                  : atlasCoffee,
            ),
          ),
          segments: [
            for (final kind in StoryKind.values)
              ButtonSegment(
                value: kind,
                label: Padding(
                  padding: EdgeInsets.only(
                    left: kind.index == 0 ? 6 : 0,
                    right: kind.index == 1 ? 6 : 0,
                  ),
                  child: Text(
                    kind == StoryKind.relationship ? 'İlişki' : 'Arkadaşlık',
                  ),
                ),
              ),
          ],
          selected: {_kind},
          onSelectionChanged: (value) => setState(() => _kind = value.single),
        ),
      );
    },
  );
  @override
  Widget build(BuildContext context) => MoonGuide(
    id: _first == null || _second == null
        ? 'moon-harmony'
        : 'moon-harmony-story',
    ready: _first == null || _second == null || _storiesReady,
    child: Scaffold(
      appBar: _harmonyAppBar(context),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'İki burç, küçük bir hikâye.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Literata',
                fontSize: 18,
                color: atlasMuted,
              ),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, box) {
                final first = _picker(first: true);
                final second = _picker(first: false);
                if (MediaQuery.textScalerOf(context).scale(14) > 19 ||
                    box.maxWidth < 300) {
                  return Column(
                    children: [first, const SizedBox(height: 12), second],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: first),
                    const SizedBox(width: 12),
                    Expanded(child: second),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            KeyedSubtree(
              key: const ValueKey('harmony-kind-selector'),
              child: _kindSelector(),
            ),
            const SizedBox(height: 16),
            if (_first == null || _second == null)
              const Text(
                'Hikâyeni görmek için iki burç seç. Aynı burcu da seçebilirsin.',
              )
            else
              FutureBuilder<ZodiacStories>(
                future: _stories,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Column(
                      children: [
                        const AtlasNotice(
                          'Hikâyeler açılamadı. Yeniden deneyebilirsin.',
                        ),
                        TextButton(
                          onPressed: () =>
                              setState(() => _stories = _loadStories()),
                          child: const Text('Yeniden dene'),
                        ),
                      ],
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final signs = [_first!, _second!]
                    ..sort((a, b) => a.index.compareTo(b.index));
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        liveRegion: true,
                        child: Card(
                          key: const ValueKey('harmony-story'),
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${signs[0].label} · ${signs[1].label}',
                                  style: const TextStyle(
                                    fontFamily: 'Literata',
                                    fontSize: 23,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  snapshot.data!.story(
                                    _first!,
                                    _second!,
                                    _kind,
                                  ),
                                  style: const TextStyle(height: 1.65),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      AtlasActionWidth(
                        child: OutlinedButton(
                          onPressed: () => _chooseSign(first: true),
                          key: const ValueKey('harmony-another'),
                          child: const Text('Başka bir ikili dene'),
                        ),
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    ),
  );
}

// Keep the new long title fully readable on narrow screens and large text.
AppBar _harmonyAppBar(BuildContext context) {
  const title = 'Burçların Tatlı Uyumu';
  final style = Theme.of(context).textTheme.titleLarge!;
  final scaler = MediaQuery.textScalerOf(context);
  final painter = TextPainter(
    text: TextSpan(text: title, style: style),
    textScaler: scaler,
    textDirection: Directionality.of(context),
  )..layout(maxWidth: math.max(80, MediaQuery.sizeOf(context).width - 88));
  final height = math.max(kToolbarHeight, painter.height + 20);
  painter.dispose();
  return AppBar(
    toolbarHeight: height,
    title: Text(
      title,
      style: style,
      textScaler: scaler,
      softWrap: true,
      overflow: TextOverflow.visible,
    ),
  );
}
