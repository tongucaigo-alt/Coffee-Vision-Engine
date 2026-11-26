import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// Wishes have their own local file; never enter readings, exports or AI.
class WishEntry {
  const WishEntry({required this.id, required this.text, required this.date});
  final String id, text;
  final DateTime date;
  Map<String, Object> toJson() => {
    'id': id,
    'text': text,
    'date': date.toIso8601String(),
  };
  factory WishEntry.fromJson(Map<String, dynamic> json) {
    final entry = WishEntry(
      id: json['id'] as String,
      text: json['text'] as String,
      date: DateTime.parse(json['date'] as String),
    );
    if (entry.id.isEmpty ||
        entry.text.trim().isEmpty ||
        entry.text.length > 4000) {
      throw const FormatException('Dilek defteri okunamadı.');
    }
    return entry;
  }
}

class WishStore {
  WishStore(this.directory);
  final Directory directory;
  static final Map<String, Future<void>> _tails = {};
  String get _key => Platform.isWindows
      ? p.normalize(directory.absolute.path).toLowerCase()
      : p.normalize(directory.absolute.path);
  File get _file => File(p.join(directory.path, 'wishes.json'));

  Future<List<WishEntry>> _read() async {
    if (!await _file.exists()) return [];
    final json = jsonDecode(await _file.readAsString()) as Map;
    if (json['version'] != 1 || json['entries'] is! List) {
      throw const FormatException('Dilek defteri okunamadı.');
    }
    final entries = (json['entries'] as List)
        .map((e) => WishEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    if (entries.map((e) => e.id).toSet().length != entries.length) {
      throw const FormatException('Dilek defteri okunamadı.');
    }
    return entries;
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    final key = _key;
    final next = (_tails[key] ?? Future<void>.value()).then((_) => action());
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

  Future<List<WishEntry>> entries() => _serial(
    () async => (await _read())..sort((a, b) => b.date.compareTo(a.date)),
  );

  Future<void> _write(List<WishEntry> entries) async {
    await directory.create(recursive: true);
    final pending = File(p.join(directory.path, 'wishes.pending'));
    await pending.writeAsString(
      jsonEncode({
        'version': 1,
        'entries': entries.map((e) => e.toJson()).toList(),
      }),
      flush: true,
    );
    await pending.rename(_file.path);
  }

  /// A reserved ID makes repeated release taps idempotent.
  Future<void> save(String text, DateTime date, {required String id}) =>
      _serial(() async {
        final value = text.trim();
        if (value.isEmpty || value.length > 4000 || id.isEmpty) {
          throw ArgumentError('Dileğini en fazla 4000 karakterle yaz.');
        }
        final entries = await _read();
        if (entries.any((e) => e.id == id)) return;
        entries.add(WishEntry(id: id, text: value, date: date));
        await _write(entries);
      });
  Future<void> delete(String id) => _serial(() async {
    final entries = await _read();
    entries.removeWhere((e) => e.id == id);
    await _write(entries);
  });
}

/// Volatile release state: the unchecked path never even opens the store.
class WishRelease {
  WishRelease(this.store) : id = const Uuid().v4();
  final WishStore store;
  final String id;
  bool _busy = false;
  bool released = false;
  Future<bool> release(
    String text, {
    required bool save,
    DateTime? date,
  }) async {
    if (_busy || released || text.trim().isEmpty) return false;
    _busy = true;
    try {
      if (save) await store.save(text, date ?? DateTime.now(), id: id);
      released = true;
      return true;
    } finally {
      _busy = false;
    }
  }
}
