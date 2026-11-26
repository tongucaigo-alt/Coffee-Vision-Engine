import 'dart:async';
import 'package:flutter/material.dart';
import 'atlas_design.dart';
import 'note_failure.dart';
import 'umay_guide_scope.dart';

class UmayMessage extends StatelessWidget {
  const UmayMessage(this.message, {this.actions = const [], super.key});
  final String message;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final compact =
          box.maxWidth < 300 || MediaQuery.textScalerOf(context).scale(14) > 22;
      final bubble = Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: atlasCard,
          border: Border.all(color: atlasBorder),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Umay',
              style: TextStyle(
                color: atlasSageInk,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(message),
            if (actions.isNotEmpty)
              Wrap(spacing: 8, runSpacing: 4, children: actions),
          ],
        ),
      );
      final avatar = Image.asset(
        'assets/umay/umay-speaking-right.png',
        width: 64,
        height: 76,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [avatar, bubble],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  avatar,
                  const SizedBox(width: 8),
                  Expanded(child: bubble),
                ],
              ),
      );
    },
  );
}

typedef NoteStar = ({String id, String label});
Future<void> manageNoteStars(
  BuildContext context, {
  required Future<List<NoteStar>> Function() load,
  required Future<void> Function(String) remove,
}) async {
  await showDialog<void>(
    context: context,
    builder: (context) => _ManageStars(load: load, remove: remove),
  );
}

class _ManageStars extends StatefulWidget {
  const _ManageStars({required this.load, required this.remove});
  final Future<List<NoteStar>> Function() load;
  final Future<void> Function(String) remove;
  @override
  State<_ManageStars> createState() => _ManageStarsState();
}

class _ManageStarsState extends State<_ManageStars> {
  late Future<List<NoteStar>> _rows = widget.load();
  bool _busy = false;
  String? _error;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Yıldızlarını yönet'),
    content: SizedBox(
      width: 400,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Kaldırmak istediğin yıldızı sen seç. Fal ve notu silinmez.',
            ),
            if (_error != null) Text(_error!),
            FutureBuilder<List<NoteStar>>(
              future: _rows,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Text('Yıldızlar okunamadı. Kayıtlar korunuyor.');
                }
                if (!snapshot.hasData) return const CircularProgressIndicator();
                return Column(
                  children: [
                    for (final row in snapshot.data!)
                      ListTile(
                        title: Text(row.label),
                        trailing: IconButton(
                          tooltip: 'Yıldızı kaldır',
                          icon: const Icon(Icons.star),
                          onPressed: _busy
                              ? null
                              : () async {
                                  setState(() => _busy = true);
                                  try {
                                    await widget.remove(row.id);
                                    if (mounted) {
                                      setState(() => _rows = widget.load());
                                    }
                                  } catch (_) {
                                    if (mounted) {
                                      setState(
                                        () => _error =
                                            'Yıldız kaldırılamadı. Yeniden deneyebilirsin.',
                                      );
                                    }
                                  } finally {
                                    if (mounted) setState(() => _busy = false);
                                  }
                                },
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
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Nota dön'),
      ),
    ],
  );
}

/// The prompt appears only once after this footer enters the reading viewport.
/// The parent persists acknowledgement before it becomes visible.
class ReadingNote extends StatefulWidget {
  const ReadingNote({
    required this.note,
    required this.save,
    required this.manageStars,
    this.promptPending = false,
    this.onPromptSeen,
    this.onSaved,
    super.key,
  });
  final String note;
  final bool promptPending;
  final Future<void> Function(String) save;
  final Future<void> Function() manageStars;
  final Future<void> Function()? onPromptSeen, onSaved;
  @override
  State<ReadingNote> createState() => _ReadingNoteState();
}

class _ReadingNoteState extends State<ReadingNote> {
  late String _note = widget.note;
  ScrollPosition? _scroll;
  bool _checking = false,
      _prompt = false,
      _dismissed = false,
      _acknowledged = false;
  bool _guideBlocksPrompt = false;
  @override
  void didUpdateWidget(ReadingNote old) {
    super.didUpdateWidget(old);
    if (old.note != widget.note) _note = widget.note;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _guideBlocksPrompt = UmayGuideScope.blocksPromptsOf(context);
    _scroll?.removeListener(_check);
    _scroll = Scrollable.maybeOf(context)?.position;
    _scroll?.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (!mounted ||
        _guideBlocksPrompt ||
        _checking ||
        _acknowledged ||
        _dismissed ||
        !widget.promptPending ||
        _note.isNotEmpty ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final screen = MediaQuery.sizeOf(context);
    if (rect.top < 0 ||
        rect.bottom > screen.height - MediaQuery.paddingOf(context).bottom ||
        rect.bottom <= 0) {
      return;
    }
    _checking = true;
    unawaited(() async {
      try {
        await widget.onPromptSeen?.call();
        _acknowledged = true;
        if (mounted) setState(() => _prompt = true);
      } catch (_) {
        /* A failed acknowledgement must not consume the prompt. */
      } finally {
        _checking = false;
      }
    }());
  }

  @override
  void dispose() {
    _scroll?.removeListener(_check);
    super.dispose();
  }

  Future<void> _edit() async {
    final saved = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _NoteEditor(
        initial: _note,
        save: widget.save,
        manageStars: widget.manageStars,
      ),
    );
    if (saved == null || !mounted) return;
    setState(() {
      _note = saved;
      _prompt = false;
    });
    await widget.onSaved?.call();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_note.isNotEmpty) ...[
        const SizedBox(height: 12),
        const Text(
          'Kişisel notun',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        SelectableText(_note),
      ],
      if (_prompt && !_dismissed && _note.isEmpty)
        UmayMessage(
          'Bu fala bir not eklemek ister misin?',
          actions: [
            TextButton(onPressed: _edit, child: const Text('Not ekle')),
            TextButton(
              onPressed: () => setState(() => _dismissed = true),
              child: const Text('Şimdi değil'),
            ),
          ],
        )
      else
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _edit,
            icon: const Icon(Icons.edit_note),
            label: Text(_note.isEmpty ? 'Not ekle' : 'Notu düzenle'),
          ),
        ),
    ],
  );
}

class _NoteEditor extends StatefulWidget {
  const _NoteEditor({
    required this.initial,
    required this.save,
    required this.manageStars,
  });
  final String initial;
  final Future<void> Function(String) save;
  final Future<void> Function() manageStars;
  @override
  State<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<_NoteEditor> {
  late final _text = TextEditingController(text: widget.initial);
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save({bool delete = false}) async {
    setState(() => _busy = true);
    try {
      final text = delete ? '' : _text.text.trim();
      await widget.save(text);
      if (mounted) Navigator.pop(context, text);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is NoteStarLimit
              ? error.message
              : 'Not kaydedilemedi. Yazdığın metin burada korunuyor; yeniden deneyebilirsin.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Kişisel notun'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Notun telefonda saklanır. Not eklenince falın yıldızlanır.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _text,
                minLines: 3,
                maxLines: 8,
                maxLength: 6000,
                enabled: !_busy,
                decoration: const InputDecoration(labelText: 'Notun'),
              ),
              if (_error != null)
                UmayMessage(
                  _error!,
                  actions: [
                    TextButton(
                      onPressed: _busy ? null : widget.manageStars,
                      child: const Text('Yıldızları yönet'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.initial.isNotEmpty)
          TextButton(
            onPressed: _busy ? null : () => _save(delete: true),
            child: const Text('Notu sil'),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        TextButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Kaydediliyor…' : 'Kaydet'),
        ),
      ],
    ),
  );
}
