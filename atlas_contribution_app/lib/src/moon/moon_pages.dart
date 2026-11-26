import 'umay_moon_guides.dart';
import '../umay_guide_scope.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../atlas_design.dart';
import '../ai/ai_runtime.dart';
import '../dream_stone_pages.dart';
import '../dream_stone_wallet.dart';
import '../reading_note.dart';
import '../reading_speech.dart';
import '../user_profile_store.dart';
import 'dream_runtime.dart';
import 'dream_store.dart';
import 'horoscope.dart';
import 'horoscope_display.dart';
import 'moon_date_format.dart';
import 'moon_extras_pages.dart';
import 'moon_home_buttons.dart';
import 'wish_store.dart';

/// New journal initialization cannot block the established coffee startup.
class MoonEntryPage extends StatefulWidget {
  const MoonEntryPage({
    required this.directory,
    required this.ai,
    required this.profile,
    required this.horoscope,
    this.dream,
    this.createDream = DreamRuntime.create,
    super.key,
  });
  final Directory directory;
  final AiRuntime? ai;
  final UserProfileStore profile;
  final HoroscopeService horoscope;
  final DreamRuntime? dream;
  final Future<DreamRuntime> Function(Directory, AiRuntime?) createDream;
  @override
  State<MoonEntryPage> createState() => _MoonEntryPageState();
}

class _MoonEntryPageState extends State<MoonEntryPage> {
  DreamRuntime? _runtime;
  String? _error;
  bool _owns = false;
  bool _offeredUnlock = false;
  bool _hasDreams = false, _hasWishes = false;
  late final _wishes = WishStore(
    Directory('${widget.directory.parent.path}/wish-local'),
  );
  @override
  void initState() {
    super.initState();
    _runtime = widget.dream;
    if (_runtime == null) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final runtime = await widget.createDream(widget.directory, widget.ai);
      if (!mounted) {
        runtime.dispose();
        return;
      }
      setState(() {
        _runtime = runtime;
        _owns = true;
      });
      if (DreamStoneScope.enabled(context)) unawaited(_checkArchive());
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Rüya günlüğü açılamadı. Kayıtlar silinmedi; yeniden deneyebilirsin.',
        );
      }
    }
  }

  @override
  void dispose() {
    if (_owns) _runtime?.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wallet = DreamStoneScope.watch(context);
    if (!DreamStoneScope.enabled(context) ||
        wallet?.moonOpen == true ||
        _offeredUnlock) {
      return;
    }
    _offeredUnlock = true;
    unawaited(_checkArchive());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        await _offerUnlock();
      }
    });
  }

  Future<void> _checkArchive() async {
    final dream = _runtime;
    final dreams = await dream?.store
        .entries()
        .then((entries) => entries.isNotEmpty)
        .catchError((Object _) => false);
    final wishes = await _wishes
        .entries()
        .then((entries) => entries.isNotEmpty)
        .catchError((Object _) => false);
    if (mounted) {
      setState(() {
        if (dream != null) _hasDreams = dreams == true;
        _hasWishes = wishes;
      });
    }
  }

  void _openArchive(String id) {
    final dream = _runtime;
    if (id == 'dream' && dream == null) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => id == 'dream'
            ? DreamJournalPage(runtime: dream!, readOnly: true)
            : WishJournalPage(store: _wishes),
      ),
    );
  }

  Future<void> _offerUnlock({String? feature, String? explanation}) async {
    final wallet = DreamStoneScope.read(context);
    if (wallet?.moonOpen == true) return;
    final archive = switch (feature) {
      'dream' when _hasDreams => (
        label: 'Eski rüyalarımı oku',
        open: () => _openArchive('dream'),
      ),
      'wish' when _hasWishes => (
        label: 'Eski dileklerimi oku',
        open: () => _openArchive('wish'),
      ),
      _ => null,
    };
    final accepted = await showUmayPrompt(
      context,
      message:
          explanation ??
          '5 Rüya Taşı harcayarak Ay Işığı’nı kalıcı olarak açabilirsin.',
      dismiss: feature == null ? 'Göz at' : 'Kapat',
      accept: '5 taşla aç',
      extraAction: archive,
    );
    if (!mounted || !accepted) return;
    if (wallet == null) {
      await showWalletUnavailable(context);
    } else {
      await _confirmUnlock(wallet);
    }
  }

  Future<void> _confirmUnlock(DreamStoneWallet wallet) async {
    await wallet.refresh();
    if (!mounted) return;
    if (!wallet.moonOpen && !wallet.gifted) {
      if (!await offerStones(context,wallet,'moon') || !mounted) return;
    }
    while (!wallet.moonOpen && wallet.available < 5) {
      if (!mounted) return;
      final shop = await showUmayPrompt(
        context,
        message:
            'Ay Işığı’nı açmak için 5 Rüya Taşı gerekiyor. Bakiyen: ${wallet.balance}.',
        dismiss: 'Şimdi değil',
        accept: 'Taş paketlerini gör',
      );
      if (!mounted || !shop) return;
      if (!await openStoneStore(context, wallet, returnAfterPurchase: true)) {
        return;
      }
    }
    if (!mounted || wallet.moonOpen) return;
    final accepted = await showUmayPrompt(
      context,
      message:
          '5 Rüya Taşı harcayınca Ay Işığı’ndaki beş özelliğe kalıcı erişimin olacak.',
      balance: wallet.balance,
      remaining: wallet.balance - 5,
      dismiss: 'Vazgeç',
      accept: 'Ay Işığı’nı aç',
    );
    if (!mounted || !accepted) return;
    try {
      final opened = await wallet.openMoon();
      if (mounted) {
        showUmayNotice(
          context,
          opened
              ? 'Ay Işığı açıldı.'
              : 'Bakiyen değişti. Taşlarını kontrol edip tekrar dene.',
        );
      }
    } catch (_) {
      if (mounted) {
        showUmayNotice(context, 'Ay Işığı açılamadı. Yeniden deneyebilirsin.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => MoonHomePage(
    directory: widget.directory.parent,
    dream: _runtime,
    error: _error,
    profile: widget.profile,
    horoscope: widget.horoscope,
    onLockedFeature: (id, explanation) =>
        _offerUnlock(feature: id, explanation: explanation),
    archiveActions: [
      if (_hasDreams)
        (label: 'Eski rüyalarım', open: () => _openArchive('dream')),
      if (_hasWishes)
        (label: 'Eski dileklerim', open: () => _openArchive('wish')),
    ],
  );
}

class MoonHomePage extends StatelessWidget {
  const MoonHomePage({
    required this.dream,
    required this.profile,
    required this.horoscope,
    this.directory,
    this.error,
    this.onLockedFeature,
    this.archiveActions = const [],
    super.key,
  });
  final DreamRuntime? dream;
  final UserProfileStore profile;
  final HoroscopeService horoscope;
  final String? error;
  final Directory? directory;
  final void Function(String, String)? onLockedFeature;
  final List<({String label, VoidCallback open})> archiveActions;
  @override
  Widget build(BuildContext context) {
    final wallet = DreamStoneScope.watch(context);
    final locked = DreamStoneScope.enabled(context) && wallet?.moonOpen != true;
    MoonHomeAction action(
      String id,
      String title,
      String asset,
      String explanation,
      VoidCallback? open,
    ) => MoonHomeAction(
      id,
      title,
      asset,
      locked ? () => onLockedFeature?.call(id, explanation) : open,
      locked: locked,
    );
    return SafeArea(
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              24,
              MediaQuery.sizeOf(context).height < 650 ? 16 : 24,
              24,
              0,
            ),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.nightlight_round,
                    size: 44,
                    color: atlasSageInk,
                  ),
                  SizedBox(
                    height: MediaQuery.sizeOf(context).height < 650 ? 8 : 16,
                  ),
                  const Text(
                    'Ay Işığı',
                    key: ValueKey('moon-welcome'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Literata', fontSize: 28),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Bir rüya, bir dilek, bir de sürpriz.',
                    textAlign: TextAlign.center,
                  ),
                  const Text(
                    'Bugün sezgilerin ne diyor?',
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(
                    height: MediaQuery.sizeOf(context).height < 650 ? 22 : 28,
                  ),
                  if (error != null) AtlasNotice(error!),
                ],
              ),
            ),
          ),
          MoonHomeButtons(
            actions: [
              action(
                'dream',
                'Rüya Günlüğü',
                'assets/moon-home/01-ruya-gunlugu.png',
                'Rüya Günlüğü’nde rüyalarını yazabilir ve dilediğinde yorumlatabilirsin.',
                dream == null
                    ? null
                    : () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DreamJournalPage(runtime: dream!),
                        ),
                      ),
              ),
              action(
                'horoscope',
                'Günlük Burcum',
                'assets/moon-home/02-gunluk-burcum.png',
                'Günlük Burcum’da burcunun bugünkü yorumunu okuyabilirsin.',
                () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DailyHoroscopePage(
                      profile: profile,
                      service: horoscope,
                    ),
                  ),
                ),
              ),
              action(
                'wish',
                'Dilek Feneri',
                'assets/moon-home/03-dilek-feneri.png',
                'Dilek Feneri’nde dileğini gökyüzüne bırakabilir ve istersen saklayabilirsin.',
                (directory ?? dream?.store.directory.parent) == null
                    ? null
                    : () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => WishLanternPage(
                            store: WishStore(
                              Directory(
                                '${(directory ?? dream!.store.directory.parent).path}/wish-local',
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
              action(
                'intuition',
                'Sezgi Oyunu',
                'assets/moon-home/04-sezgi-oyunu.png',
                'Sezgi Oyunu’nda taşını seçerek yıldızın yerini tahmin edebilirsin.',
                () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(builder: (_) => const IntuitionGamePage()),
                ),
              ),
              action(
                'harmony',
                'Burçların Tatlı Uyumu',
                'assets/moon-home/05-burclarin-tatli-uyumu.png',
                'Burçların Tatlı Uyumu’nda iki burcun ilişki ve arkadaşlık hikâyelerini keşfedebilirsin.',
                () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(builder: (_) => const ZodiacHarmonyPage()),
                ),
              ),
            ],
          ),
          if (locked && archiveActions.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              sliver: SliverToBoxAdapter(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    for (final archive in archiveActions)
                      TextButton(
                        onPressed: archive.open,
                        child: Text(archive.label),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class DreamJournalPage extends StatefulWidget {
  const DreamJournalPage({
    required this.runtime,
    this.readOnly = false,
    super.key,
  });
  final DreamRuntime runtime;
  final bool readOnly;
  @override
  State<DreamJournalPage> createState() => _DreamJournalPageState();
}

class _DreamJournalPageState extends State<DreamJournalPage> {
  List<DreamEntry>? _entries;
  DateTime? _date;
  bool _stars = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final entries = await widget.runtime.store.entries();
      if (mounted) {
        setState(() {
          _entries = entries;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Rüya günlüğü okunamadı. Kayıtlar silinmedi; yeniden deneyebilirsin.',
        );
      }
    }
  }

  Future<void> _open(DreamEntry entry) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => DreamReadingPage(
          runtime: widget.runtime,
          entry: entry,
          readOnly: widget.readOnly,
        ),
      ),
    );
    await _load();
  }

  Future<void> _write() async {
    if (widget.readOnly) return;
    final entry = await Navigator.push<DreamEntry>(
      context,
      MaterialPageRoute(
        builder: (_) => DreamWritePage(store: widget.runtime.store),
      ),
    );
    if (entry != null && mounted) {
      await _open(entry);
    } else {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _entries
        ?.where(
          (e) =>
              (_date == null || e.day == dreamDay(_date!)) &&
              (!_stars || e.starred),
        )
        .toList();
    final isEmptyJournal = _error == null && _entries?.isEmpty == true;
    final writeButton = AtlasPrimaryButton.icon(
      key: const ValueKey('dream-write'),
      onPressed: _error == null ? _write : null,
      icon: const Icon(Icons.edit_outlined),
      label: const Text('Rüyamı yaz'),
    );
    return MoonGuide(
      id: 'moon-dream-journal',
      ready: !widget.readOnly && _entries != null && _error == null,
      child: Scaffold(
        appBar: AppBar(title: const Text('Rüya Günlüğü')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (!isEmptyJournal && !widget.readOnly) ...[
                writeButton,
                const SizedBox(height: 8),
                const Text('Yorum yalnız sen istediğinde hazırlanır.'),
                const SizedBox(height: 16),
              ],
              if (_entries?.isNotEmpty == true) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: const ValueKey('dream-filter-date'),
                      style: const ButtonStyle(
                        minimumSize: WidgetStatePropertyAll(Size(0, 52)),
                      ),
                      icon: const Icon(Icons.calendar_month),
                      label: Text(
                        _date == null
                            ? 'Takvimden gün seç'
                            : moonLongDate(_date!),
                      ),
                      onPressed: () async {
                        final date = await showDatePicker(
                          context: context,
                          initialDate: _date ?? DateTime.now(),
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2200),
                          helpText: 'Rüyalarını görmek istediğin günü seç',
                          cancelText: 'Vazgeç',
                          confirmText: 'Seç',
                          fieldLabelText: 'Tarih',
                          fieldHintText: 'gg/aa/yyyy',
                          errorFormatText: 'Tarihi gün/ay/yıl olarak yaz.',
                          errorInvalidText: 'Geçerli bir tarih seç.',
                        );
                        if (date != null && mounted) {
                          setState(() => _date = date);
                        }
                      },
                    ),
                    if (_date != null)
                      TextButton(
                        onPressed: () => setState(() => _date = null),
                        child: const Text('Tüm günler'),
                      ),
                    Semantics(
                      selected: _stars,
                      child: OutlinedButton.icon(
                        key: const ValueKey('dream-filter-stars'),
                        style: ButtonStyle(
                          minimumSize: const WidgetStatePropertyAll(
                            Size(0, 52),
                          ),
                          foregroundColor: WidgetStatePropertyAll(
                            _stars ? atlasCard : atlasInk,
                          ),
                        ),
                        icon: Icon(_stars ? Icons.star : Icons.star_border),
                        label: Text(
                          'Yıldızlılar · ${_entries?.where((e) => e.starred).length ?? 0}/20',
                        ),
                        onPressed: () => setState(() => _stars = !_stars),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              if (_error != null) ...[
                AtlasNotice(_error!),
                TextButton(onPressed: _load, child: const Text('Yeniden dene')),
              ] else if (rows == null)
                const Center(child: CircularProgressIndicator())
              else if (rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 28,
                    horizontal: 16,
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.auto_stories_outlined,
                        size: 40,
                        color: atlasSageInk,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.readOnly
                            ? 'Kayıtlı rüya yok.'
                            : isEmptyJournal
                            ? 'İlk rüyanı buraya bırak.'
                            : 'Bu seçimde kayıtlı rüyan yok.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: 'Literata',
                          fontSize: 22,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (!widget.readOnly)
                        Text(
                          isEmptyJournal
                              ? 'Bir görüntü, bir his ya da tek bir cümleyle başlayabilirsin.'
                              : 'Başka bir gün seçebilir ya da yeni bir rüya yazabilirsin.',
                          textAlign: TextAlign.center,
                        ),
                      if (isEmptyJournal && !widget.readOnly) ...[
                        const SizedBox(height: 20),
                        writeButton,
                        const SizedBox(height: 8),
                        const Text(
                          'Yorum yalnız sen istediğinde hazırlanır.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ),
                )
              else
                for (final entry in rows)
                  Card(
                    key: ValueKey('dream-entry-${entry.id}'),
                    child: ListTile(
                      leading: Icon(
                        entry.starred ? Icons.star : Icons.nightlight_outlined,
                        color: atlasSageInk,
                      ),
                      title: Text(
                        entry.text,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${moonShortDay(entry.day)} · ${entry.interpretation == null ? 'Rüya kaydedildi' : 'Yorum kayıtlı'}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open(entry),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class DreamWritePage extends StatefulWidget {
  const DreamWritePage({required this.store, super.key});
  final DreamStore store;
  @override
  State<DreamWritePage> createState() => _DreamWritePageState();
}

class _DreamWritePageState extends State<DreamWritePage> {
  final _text = TextEditingController();
  final _id = const Uuid().v4();
  late final DateTime _date = widget.store.now();
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final entry = await widget.store.save(_text.text, _date, id: _id);
      if (mounted) Navigator.pop(context, entry);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Rüya kaydedilemedi. Yazdığın metin burada korunuyor; yeniden deneyebilirsin.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _leave() async {
    if (_busy) return false;
    if (_text.text.trim().isEmpty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: DreamStoneScope.read(context) == null
            ? null
            : const UmayAlertPortrait(),
        title: const Text('Rüyanı kaydetmeden çıkma'),
        content: const Text('Yazdığın rüyayı kaydetmek için düzenlemeye dön.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Yazmaya devam et'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Kaydetmeden çık'),
          ),
        ],
      ),
    );
    return discard == true;
  }

  @override
  Widget build(BuildContext context) => MoonGuide(
    id: 'moon-dream-write',
    ready: !_busy && _error == null,
    child: Builder(
      builder: (guideContext) => PopScope(
        canPop: _text.text.isEmpty && !_busy,
        onPopInvokedWithResult: (didPop, _) async {
          if (UmayGuideScope.isShowingOf(guideContext)) return;
          if (!didPop && await _leave() && context.mounted) {
            Navigator.pop(context);
          }
        },
        child: Scaffold(
          appBar: AppBar(title: const Text('Rüyamı yaz')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(moonLongDate(_date)),
                const SizedBox(height: 8),
                const Text('Rüyan bu telefona kaydedilir.'),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('dream-text'),
                  controller: _text,
                  onChanged: (_) => setState(() {}),
                  enabled: !_busy,
                  minLines:
                      MediaQuery.sizeOf(context).height -
                              MediaQuery.viewInsetsOf(context).bottom <
                          600
                      ? 3
                      : 5,
                  maxLines: 12,
                  maxLength: 12000,
                  buildCounter:
                      (
                        context, {
                        required currentLength,
                        required isFocused,
                        required maxLength,
                      }) => currentLength < 11000
                      ? null
                      : Text(
                          '$currentLength/$maxLength',
                          style: Theme.of(context).textTheme.bodySmall,
                          semanticsLabel: MaterialLocalizations.of(context)
                              .remainingTextFieldCharacterCount(
                                maxLength! - currentLength,
                              ),
                        ),
                  decoration: const InputDecoration(
                    labelText: 'Rüyan',
                    hintText: 'Hatırladıklarını buraya yaz…',
                    alignLabelWithHint: true,
                  ),
                ),
                if (_error != null) AtlasNotice(_error!),
                const SizedBox(height: 16),
                AtlasPrimaryButton(
                  key: const ValueKey('dream-save'),
                  style: ButtonStyle(
                    foregroundColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.disabled)
                          ? atlasInk
                          : atlasCard,
                    ),
                  ),
                  onPressed: _busy || _text.text.trim().isEmpty ? null : _save,
                  child: Text(_busy ? 'Kaydediliyor…' : 'Rüyamı kaydet'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class DreamReadingPage extends StatefulWidget {
  const DreamReadingPage({
    required this.runtime,
    required this.entry,
    this.readOnly = false,
    super.key,
  });
  final DreamRuntime runtime;
  final DreamEntry entry;
  final bool readOnly;
  @override
  State<DreamReadingPage> createState() => _DreamReadingPageState();
}

class _DreamReadingPageState extends State<DreamReadingPage> {
  late DreamEntry _entry = widget.entry;
  String? _error;
  @override
  void initState() {
    super.initState();
    widget.runtime.addListener(_changed);
    _reload();
  }

  void _changed() => unawaited(_reload());
  Future<void> _reload() async {
    try {
      final entry = await widget.runtime.store.get(_entry.id);
      if (mounted && entry != null) setState(() => _entry = entry);
    } catch (_) {
      if (mounted) setState(() => _error = 'Rüya okunamadı. Kayıt korunuyor.');
    }
  }

  @override
  void dispose() {
    widget.runtime.removeListener(_changed);
    if (!widget.readOnly) {
      unawaited(widget.runtime.cancel(_entry.id).catchError((Object _) {}));
    }
    super.dispose();
  }

  Future<void> _interpret() async {
    if (widget.readOnly) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: DreamStoneScope.read(context) == null
            ? null
            : const UmayAlertPortrait(),
        title: const Text('Rüyamı yorumla'),
        content: const Text(
          'Yalnız bu rüyanın metni yorum hizmetine gönderilecek. İnternet bağlantısı gerekir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Rüyamı yorumla'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.runtime.generate(_entry.id);
      await _reload();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Yorum başlatılamadı. Rüyan korunuyor.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.runtime.busy(_entry.id);
    return MoonGuide(
      id: _entry.interpretation == null
          ? 'moon-dream-saved'
          : 'moon-dream-reading',
      ready:
          !widget.readOnly && !busy && _error == null && _entry.error == null,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Rüyam'),
          actions: [
            if (_entry.interpretation != null && !widget.readOnly)
              IconButton(
                key: const ValueKey('dream-star'),
                tooltip: _entry.starred ? 'Yıldızı kaldır' : 'Yıldızla',
                icon: Icon(_entry.starred ? Icons.star : Icons.star_border),
                onPressed: () async {
                  try {
                    await widget.runtime.store.setStarred(
                      _entry.id,
                      !_entry.starred,
                    );
                    await _reload();
                  } catch (_) {
                    if (mounted) {
                      setState(
                        () => _error =
                            '20 rüya yorumu yıldızlı. Önce bir yıldızı kaldır.',
                      );
                    }
                  }
                },
              ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(moonLongDay(_entry.day)),
              const SizedBox(height: 12),
              SelectableText(
                _entry.text,
                key: const ValueKey('dream-original'),
              ),
              const SizedBox(height: 24),
              if (_error != null) AtlasNotice(_error!),
              if (_entry.error != null) AtlasNotice(_entry.error!),
              if (_entry.interpretation == null && widget.readOnly)
                const Text(
                  'Yeni bir yorum hazırlamak için Ay Işığı’nı açabilirsin.',
                )
              else if (busy) ...[
                const LinearProgressIndicator(),
                TextButton(
                  onPressed: () => widget.runtime.cancel(_entry.id),
                  child: const Text('Yorumu iptal et'),
                ),
              ] else if (_entry.interpretation == null) ...[
                AtlasPrimaryButton(
                  buttonKey: const ValueKey('dream-interpret'),
                  onPressed: _interpret,
                  child: const Text('Rüyamı yorumla'),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Rüyan kaydedildi. İstersen daha sonra da yorumlatabilirsin.',
                ),
              ] else ...[
                const Text(
                  'Rüya yorumun',
                  style: TextStyle(fontFamily: 'Literata', fontSize: 24),
                ),
                const SizedBox(height: 16),
                SelectableText(
                  _entry.interpretation!,
                  key: const ValueKey('dream-reading'),
                  style: const TextStyle(
                    fontFamily: 'Literata',
                    fontSize: 19,
                    height: 1.6,
                  ),
                ),
                ReadingSpeechButton(
                  _entry.interpretation!,
                  key: const ValueKey('dream-speech'),
                ),
                if (widget.readOnly && _entry.note.isNotEmpty)
                  SelectableText(_entry.note)
                else if (!widget.readOnly)
                  ReadingNote(
                    key: const ValueKey('dream-notes'),
                    note: _entry.note,
                    promptPending: !_entry.notePromptSeen,
                    onPromptSeen: () =>
                        widget.runtime.store.markNotePromptSeen(_entry.id),
                    save: (text) =>
                        widget.runtime.store.saveNote(_entry.id, text),
                    onSaved: _reload,
                    manageStars: () => manageNoteStars(
                      context,
                      load: () async => [
                        for (final entry
                            in await widget.runtime.store.entries())
                          if (entry.starred)
                            (
                              id: entry.id,
                              label:
                                  '${moonShortDay(entry.day)} · ${entry.text.substring(0, entry.text.length.clamp(0, 40))}',
                            ),
                      ],
                      remove: (id) =>
                          widget.runtime.store.setStarred(id, false),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class DailyHoroscopePage extends StatefulWidget {
  const DailyHoroscopePage({
    required this.profile,
    required this.service,
    super.key,
  });
  final UserProfileStore profile;
  final HoroscopeService service;
  @override
  State<DailyHoroscopePage> createState() => _DailyHoroscopePageState();
}

class _DailyHoroscopePageState extends State<DailyHoroscopePage>
    with WidgetsBindingObserver {
  UserProfile? _profile;
  DailyHoroscope? _reading;
  String? _error;
  bool _loading = true;
  Timer? _midnight;
  int _epoch = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _armMidnight();
  }

  void _armMidnight() {
    _midnight?.cancel();
    final now = widget.service.now().toUtc().add(const Duration(hours: 3));
    final next = DateTime.utc(now.year, now.month, now.day + 1);
    _midnight = Timer(
      next.difference(
        DateTime.utc(
          now.year,
          now.month,
          now.day,
          now.hour,
          now.minute,
          now.second,
          now.millisecond,
        ),
      ),
      () {
        unawaited(ReadingSpeech.instance.stop());
        _load();
        _armMidnight();
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load();
      _armMidnight();
    }
  }

  @override
  void dispose() {
    _epoch++;
    _midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    final epoch = ++_epoch;
    setState(() {
      _loading = true;
      _reading = null;
      _error = null;
    });
    try {
      final profile = await widget.profile.read();
      final reading = profile.zodiac == null
          ? null
          : await widget.service.today(profile.zodiac!);
      if (reading != null &&
          reading.day != horoscopeDay(widget.service.now())) {
        throw HoroscopeUnavailable.unpublished;
      }
      if (mounted && epoch == _epoch) {
        setState(() {
          _profile = profile;
          _reading = reading;
        });
      }
    } catch (error) {
      if (mounted && epoch == _epoch) {
        setState(
          () => _error = error is HoroscopeUnavailable
              ? error.message
              : 'Günlük burç hizmetine ulaşılamadı. Bağlantını kontrol edip yeniden deneyebilirsin.',
        );
      }
    } finally {
      if (mounted && epoch == _epoch) setState(() => _loading = false);
    }
  }

  Future<void> _choose(ZodiacSign sign) async {
    final profile = _profile;
    if (profile == null) return;
    setState(() => _loading = true);
    try {
      await widget.profile.save(
        UserProfile(
          addressName: profile.addressName,
          zodiac: sign,
          useZodiacInReading: profile.useZodiacInReading,
          age: profile.age,
          maritalStatus: profile.maritalStatus,
        ),
      );
      await _load();
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Burç seçimin kaydedilemedi. Yeniden deneyebilirsin.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final reading = _reading;
    final text = reading == null
        ? ''
        : horoscopeDisplayText(
            reading.text,
            day: reading.day,
            sign: reading.sign.label,
          );
    final openingLength = horoscopeOpeningLength(text);
    return MoonGuide(
      id: reading == null ? 'moon-horoscope-sign' : 'moon-horoscope-reading',
      ready:
          !_loading &&
          _error == null &&
          (_profile?.zodiac == null || reading != null),
      child: Scaffold(
        appBar: AppBar(title: const Text('Günlük Burcum')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              if (reading == null) ...[
                Text(moonLongDay(horoscopeDay(widget.service.now()))),
                const SizedBox(height: 16),
              ],
              if (_loading)
                const Center(child: CircularProgressIndicator())
              else if (_error != null) ...[
                AtlasNotice(_error!),
                TextButton(onPressed: _load, child: const Text('Yeniden dene')),
              ] else if (_profile?.zodiac == null) ...[
                const Text(
                  'Günlük yorumun için burcunu seç. Başka bilgi gerekmez.',
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns =
                        constraints.maxWidth >= 260 &&
                            MediaQuery.textScalerOf(context).scale(13) <= 17
                        ? 2
                        : 1;
                    final width =
                        (constraints.maxWidth - (columns - 1) * 12) / columns;
                    return Wrap(
                      key: const ValueKey('daily-signs'),
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        for (final sign in ZodiacSign.values)
                          SizedBox(
                            width: width,
                            child: OutlinedButton(
                              key: ValueKey('daily-sign-${sign.name}'),
                              onPressed: () => _choose(sign),
                              child: Text(sign.label),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ] else if (reading != null) ...[
                Column(
                  key: const ValueKey('daily-reading-header'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reading.sign.label,
                      style: const TextStyle(
                        fontFamily: 'Literata',
                        fontSize: 28,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(moonLongDay(reading.day)),
                  ],
                ),
                const SizedBox(height: 8),
                if (text.trim().isEmpty)
                  const AtlasNotice('Bu yorumda görüntülenecek metin yok.')
                else ...[
                  ReadingSpeechButton(
                    text,
                    key: const ValueKey('daily-speech'),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: SelectableText.rich(
                        key: const ValueKey('daily-reading-body'),
                        TextSpan(
                          children: [
                            if (openingLength > 0)
                              TextSpan(
                                text: text.substring(0, openingLength),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            TextSpan(text: text.substring(openingLength)),
                          ],
                        ),
                        style: const TextStyle(
                          fontFamily: 'Literata',
                          fontSize: 19,
                          height: 1.6,
                        ),
                      ),
                    ),
                  ),
                ],
                if (reading.offline)
                  const Text('Bugünün telefona kaydedilen yorumu.'),
                const SizedBox(height: 16),
                const Text(
                  'Burç yorumları eğlence ve öz değerlendirme içindir.',
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
