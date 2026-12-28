import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// Local record store. The columns mirror the server collection planned for
/// synchronisation (kind, rid, data, deleted, rev, updated).
class Store {
  Store(this._db, [this.path]) {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS records (
        kind TEXT NOT NULL,
        rid TEXT NOT NULL,
        data TEXT NOT NULL,
        deleted INTEGER NOT NULL DEFAULT 0,
        rev INTEGER NOT NULL DEFAULT 1,
        updated TEXT NOT NULL,
        dirty INTEGER NOT NULL DEFAULT 1,
        PRIMARY KEY (kind, rid)
      )''');
  }

  factory Store.open(String path) => Store(sqlite3.open(path), path);
  factory Store.memory() => Store(sqlite3.openInMemory());

  final Database _db;
  final String? path;
  static final _random = Random.secure();

  static String newId() =>
      List.generate(16, (_) => _random.nextInt(16).toRadixString(16)).join();

  void put(String kind, String rid, Map<String, Object?> data) {
    _db.execute(
      '''INSERT INTO records (kind, rid, data, updated) VALUES (?, ?, ?, ?)
         ON CONFLICT (kind, rid) DO UPDATE SET data = excluded.data,
           deleted = 0, rev = rev + 1, updated = excluded.updated, dirty = 1''',
      [kind, rid, jsonEncode(data), _now()],
    );
  }

  /// Soft delete, so that the removal can be synchronised later.
  void delete(String kind, String rid) {
    _db.execute(
      'UPDATE records SET deleted = 1, rev = rev + 1, updated = ?, dirty = 1 '
      'WHERE kind = ? AND rid = ?',
      [_now(), kind, rid],
    );
  }

  Map<String, Map<String, Object?>> all(String kind) {
    final rows = _db.select(
      'SELECT rid, data FROM records WHERE kind = ? AND deleted = 0',
      [kind],
    );
    return {
      for (final row in rows)
        row['rid'] as String: (jsonDecode(row['data'] as String) as Map)
            .cast<String, Object?>(),
    };
  }

  /// Copy of the database next to it, taken before an update.
  void backup() {
    final from = path;
    if (from == null) return;
    final to = File(p.join(p.dirname(from), 'before-update.db'));
    if (to.existsSync()) to.deleteSync();
    _db.execute('VACUUM INTO ?', [to.path]);
  }

  void close() => _db.close();

  String _now() => DateTime.now().toUtc().toIso8601String();
}
