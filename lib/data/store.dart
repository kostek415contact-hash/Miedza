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
    // of this device only: the server account and what the server already has
    _db.execute(
      'CREATE TABLE IF NOT EXISTS local '
      '(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    );
    _db.execute(
      'CREATE TABLE IF NOT EXISTS sync_base (kind TEXT NOT NULL, '
      'rid TEXT NOT NULL, remote_id TEXT NOT NULL, rev INTEGER NOT NULL, '
      'PRIMARY KEY (kind, rid))',
    );
  }

  factory Store.open(String path) => Store(sqlite3.open(path), path);
  factory Store.memory() => Store(sqlite3.openInMemory());

  final Database _db;
  final String? path;

  /// Where photos are kept; set by tests whose store has no file.
  String? photoFolder;

  String? get photoDir =>
      path == null ? photoFolder : p.join(p.dirname(path!), 'photos');

  /// The downloaded ARiMR schedule, next to the database.
  String? get callsFile =>
      path == null ? null : p.join(p.dirname(path!), 'calls.json');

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

  /// Copy of the database next to it, taken before an update or a restore.
  void backup([String name = 'before-update.db']) {
    final from = path;
    if (from == null) return;
    final to = File(p.join(p.dirname(from), name));
    if (to.existsSync()) to.deleteSync();
    _db.execute('VACUUM INTO ?', [to.path]);
  }

  /// The whole database as one file.
  List<int> snapshot() {
    final dir = Directory.systemTemp.createTempSync('miedza');
    try {
      final file = p.join(dir.path, 'snapshot.db');
      _db.execute('VACUUM INTO ?', [file]);
      // a copy that may be shared must not carry the server session
      final copy = sqlite3.open(file);
      try {
        copy.execute('DELETE FROM local');
        copy.execute('DELETE FROM sync_base');
        copy.execute('VACUUM');
      } finally {
        copy.close();
      }
      return File(file).readAsBytesSync();
    } finally {
      dir.deleteSync(recursive: true);
    }
  }

  /// Replaces every record with those of the backup at [from], keeping the
  /// current state next to the database. Throws FormatException when the file
  /// is not a backup of this app.
  void restore(String from) {
    final check = sqlite3.open(from, mode: OpenMode.readOnly);
    try {
      check.select(
        'SELECT kind, rid, data, deleted, rev, updated FROM records LIMIT 1',
      );
    } on SqliteException {
      throw const FormatException('not a backup');
    } finally {
      check.close();
    }
    backup('before-restore.db');
    _db.execute('ATTACH DATABASE ? AS source', [from]);
    try {
      _db.execute('BEGIN');
      try {
        _db.execute('DELETE FROM records');
        _db.execute(
          'INSERT INTO records (kind, rid, data, deleted, rev, updated, dirty) '
          'SELECT kind, rid, data, deleted, rev, updated, 1 FROM source.records',
        );
        // merge with the server from the beginning
        _db.execute('DELETE FROM sync_base');
        _db.execute("DELETE FROM local WHERE key = 'cursor'");
        _db.execute('COMMIT');
      } catch (_) {
        _db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      _db.execute('DETACH DATABASE source');
    }
  }

  // what follows serves synchronisation

  String local(String key) =>
      _db.select('SELECT value FROM local WHERE key = ?', [
            key,
          ]).firstOrNull?['value']
          as String? ??
      '';

  void setLocal(String key, String value) => _db.execute(
    'INSERT OR REPLACE INTO local (key, value) VALUES (?, ?)',
    [key, value],
  );

  /// Another server or account: everything has to be compared again.
  void forgetServer() {
    _db.execute('DELETE FROM sync_base');
    _db.execute("DELETE FROM local WHERE key = 'cursor'");
    _db.execute('UPDATE records SET dirty = 1');
  }

  StoredRecord? record(String kind, String rid) =>
      _records('WHERE kind = ? AND rid = ?', [kind, rid]).firstOrNull;

  /// Changed on this device and not yet on the server.
  List<StoredRecord> unsent() => _records('WHERE dirty = 1', const []);

  List<StoredRecord> _records(String where, List<Object?> args) => [
    for (final r in _db.select(
      'SELECT kind, rid, data, deleted, rev, dirty FROM records $where',
      args,
    ))
      StoredRecord(
        kind: r['kind'] as String,
        rid: r['rid'] as String,
        data: (jsonDecode(r['data'] as String) as Map).cast<String, Object?>(),
        deleted: r['deleted'] == 1,
        rev: r['rev'] as int,
        dirty: r['dirty'] == 1,
      ),
  ];

  /// Takes the version of the server.
  void receive(
    String kind,
    String rid,
    Map<String, Object?> data, {
    required bool deleted,
  }) => _db.execute(
    '''INSERT INTO records (kind, rid, data, deleted, updated, dirty)
       VALUES (?, ?, ?, ?, ?, 0)
       ON CONFLICT (kind, rid) DO UPDATE SET data = excluded.data,
         deleted = excluded.deleted, rev = rev + 1,
         updated = excluded.updated, dirty = 0''',
    [kind, rid, jsonEncode(data), deleted ? 1 : 0, _now()],
  );

  /// Unless it was changed again since it was read as [rev].
  void markSent(String kind, String rid, int rev) => _db.execute(
    'UPDATE records SET dirty = 0 WHERE kind = ? AND rid = ? AND rev = ?',
    [kind, rid, rev],
  );

  void undelete(String kind, String rid) => _db.execute(
    'UPDATE records SET deleted = 0, rev = rev + 1, updated = ?, dirty = 1 '
    'WHERE kind = ? AND rid = ? AND deleted = 1',
    [_now(), kind, rid],
  );

  ({String id, int rev})? base(String kind, String rid) {
    final row = _db.select(
      'SELECT remote_id, rev FROM sync_base WHERE kind = ? AND rid = ?',
      [kind, rid],
    ).firstOrNull;
    return row == null
        ? null
        : (id: row['remote_id'] as String, rev: row['rev'] as int);
  }

  void setBase(String kind, String rid, String id, int rev) => _db.execute(
    'INSERT OR REPLACE INTO sync_base (kind, rid, remote_id, rev) '
    'VALUES (?, ?, ?, ?)',
    [kind, rid, id, rev],
  );

  void close() => _db.close();

  String _now() => DateTime.now().toUtc().toIso8601String();
}

class StoredRecord {
  const StoredRecord({
    required this.kind,
    required this.rid,
    required this.data,
    required this.deleted,
    required this.rev,
    required this.dirty,
  });

  final String kind, rid;
  final Map<String, Object?> data;
  final bool deleted, dirty;
  final int rev;
}
