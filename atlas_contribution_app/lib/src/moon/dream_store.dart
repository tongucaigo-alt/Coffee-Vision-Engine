import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import '../local_revision_cache.dart';
import '../note_failure.dart';

class DreamEntry {
  const DreamEntry({
    required this.id,
    required this.day,
    required this.createdAt,
    required this.text,
    this.interpretation,
    this.attemptId,
    this.state = 'saved',
    this.error,
    this.note = '',
    this.starred = false,
    this.notePromptSeen = true,
  });
  final String id, day, createdAt, text, state, note;
  final String? interpretation, attemptId, error;
  final bool starred;
  final bool notePromptSeen;
  Map<String, dynamic> toJson() => {
    'id': id,
    'day': day,
    'createdAt': createdAt,
    'text': text,
    'interpretation': interpretation,
    'attemptId': attemptId,
    'state': state,
    'error': error,
    'note': note,
    'starred': starred,
    'notePromptSeen': notePromptSeen,
  };
  factory DreamEntry.fromJson(Map<String, dynamic> j) {
    final entry = DreamEntry(
      id: j['id'] as String,
      day: j['day'] as String,
      createdAt: j['createdAt'] as String,
      text: j['text'] as String,
      interpretation: j['interpretation'] as String?,
      attemptId: j['attemptId'] as String?,
      state: j['state'] as String,
      error: j['error'] as String?,
      note: j['note'] as String? ?? '',
      starred: j['starred'] as bool? ?? false,
      notePromptSeen: j['notePromptSeen'] as bool? ?? true,
    );
    if (entry.id.isEmpty ||
        entry.text.trim().isEmpty ||
        entry.text.length > 12000 ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(entry.day) ||
        ![
          'saved',
          'running',
          'completed',
          'cancelled',
          'failed',
          'interrupted',
        ].contains(entry.state) ||
        (entry.state == 'completed' &&
            entry.interpretation?.trim().isNotEmpty != true)) {
      throw const FormatException('Rüya kaydı okunamadı. Kayıt silinmedi.');
    }
    return entry;
  }
}

String dreamDay(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

/// Private, device-only journal, excluded from all research exports.
/// All instances for the same directory share a write queue.
class DreamStore {
  DreamStore(this.directory, {DateTime Function()? now})
    : now = now ?? DateTime.now;
  final Directory directory;
  final DateTime Function() now;
  static final Map<String, Future<void>> _tails = {};
  String get _key => Platform.isWindows
      ? p.normalize(directory.absolute.path).toLowerCase()
      : p.normalize(directory.absolute.path);
  Future<Map<String, dynamic>> _read() async {
    final file = File('${directory.path}/state.json');
    if (!await file.exists()) return {'version': 1, 'entries': []};
    final data = Map<String, dynamic>.from(
      jsonDecode(await file.readAsString()) as Map,
    );
    if (data['version'] != 1 || data['entries'] is! List) {
      throw const FormatException(
        'Rüya günlüğü okunamadı. Kayıtlar silinmedi.',
      );
    }
    for (final j in data['entries'] as List) {
      DreamEntry.fromJson(Map<String, dynamic>.from(j as Map));
    }
    return data;
  }

  Future<T> _change<T>(T Function(Map<String, dynamic>) action) {
    final key = _key;
    final next = (_tails[key] ?? Future<void>.value()).then((_) async {
      final data = await _read();
      final value = action(data);
      await directory.create(recursive: true);
      final pending = File('${directory.path}/state.pending');
      await pending.writeAsString(jsonEncode(data), flush: true);
      await pending.rename('${directory.path}/state.json');
      markLocalDataChanged();
      return value;
    });
    late final Future<void> tail;
    void clear() {
      if (identical(_tails[key], tail)) _tails.remove(key);
    }

    tail = next.then<void>(
      (_) => clear(),
      onError: (Object _, StackTrace _) => clear(),
    );
    _tails[key] = tail;
    return next;
  }

  Future<List<DreamEntry>> entries() async {
    await _tails[_key];
    final data = await _read();
    return (data['entries'] as List)
        .map((j) => DreamEntry.fromJson(Map<String, dynamic>.from(j as Map)))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<DreamEntry?> get(String id) async =>
      (await entries()).where((e) => e.id == id).firstOrNull;
  Map _find(Map<String, dynamic> data, String id) =>
      (data['entries'] as List).cast<Map>().firstWhere(
        (j) => j['id'] == id,
        orElse: () => throw StateError('Rüya bulunamadı.'),
      );
  Future<DreamEntry> save(String text, DateTime date, {String? id}) =>
      _change((data) {
        final trimmed = text.trim();
        if (trimmed.isEmpty || trimmed.length > 12000) {
          throw ArgumentError('Rüyanı en fazla 12000 karakterle yaz.');
        }
        // Caller reserves one ID per editor to make a repeated save idempotent.
        final entryId = id ?? const Uuid().v4();
        final existing = (data['entries'] as List)
            .cast<Map>()
            .where((j) => j['id'] == entryId)
            .firstOrNull;
        if (existing != null) {
          return DreamEntry.fromJson(Map<String, dynamic>.from(existing));
        }
        final entry = DreamEntry(
          id: entryId,
          day: dreamDay(date),
          createdAt: now().toUtc().toIso8601String(),
          text: trimmed,
        );
        (data['entries'] as List).add(entry.toJson());
        return entry;
      });
  Future<void> recover() async {
    if (!(await entries()).any((e) => e.state == 'running')) return;
    await _change((data) {
      for (final j in (data['entries'] as List).cast<Map>()) {
        if (j['state'] == 'running') {
          j['state'] = 'interrupted';
          j['error'] =
              'Önceki yorum tamamlanmadı. Rüyan korunuyor; istersen yeniden deneyebilirsin.';
        }
      }
    });
  }

  Future<DreamEntry> begin(String id, String attemptId) => _change((data) {
    final j = _find(data, id);
    if (j['state'] == 'running' || j['state'] == 'completed') {
      throw StateError('Bu rüya için yeni yorum başlatılamaz.');
    }
    j['state'] = 'running';
    j['attemptId'] = attemptId;
    j['error'] = null;
    return DreamEntry.fromJson(Map<String, dynamic>.from(j));
  });
  Future<void> finish(
    String id,
    String attemptId,
    String state, {
    String? text,
    String? error,
  }) => _change((data) {
    final j = _find(data, id);
    if (j['attemptId'] != attemptId || j['state'] != 'running') return;
    if (!['completed', 'cancelled', 'failed'].contains(state) ||
        (state == 'completed' && text?.trim().isNotEmpty != true)) {
      throw ArgumentError('Geçersiz yorum durumu.');
    }
    j['state'] = state;
    j['interpretation'] = text;
    j['error'] = error;
    if (state == 'completed') j['notePromptSeen'] = false;
  });
  Future<void> setStarred(String id, bool value) => _change((data) {
    final j = _find(data, id);
    _checkStar(data, j, value);
    j['starred'] = value;
  });
  void _checkStar(Map data, Map j, bool value) {
    if (j['state'] != 'completed') throw StateError('Önce rüyanı yorumlat.');
    if (value &&
        j['starred'] != true &&
        (data['entries'] as List).where((e) => e['starred'] == true).length >=
            20) {
      throw const NoteStarLimit(
        '20 rüya yorumu yıldızlı. Yeni not için önce bir yıldızı kaldır. Yazdığın not bu ekranda korunuyor.',
      );
    }
  }

  Future<void> saveNote(String id, String text) => _change((data) {
    if (text.length > 6000) {
      throw ArgumentError('Not en fazla 6000 karakter olabilir.');
    }
    final j = _find(data, id);
    _checkStar(data, j, text.trim().isNotEmpty);
    j['note'] = text.trim();
    if (text.trim().isNotEmpty) j['starred'] = true;
  });
  Future<void> markNotePromptSeen(String id) => _change((data) {
    _find(data, id)['notePromptSeen'] = true;
  });
}
