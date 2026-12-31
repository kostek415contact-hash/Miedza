import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' hide Version;

import '../../domain/system/crdt.dart';

/// Kinds which stay on their device: no history is kept for them.
const _localKinds = {'setting'};

/// Local record store. `records` is what the screens read; `changes` is the
/// history it is made of and what synchronisation exchanges (see crdt.dart).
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
    _db.execute(
      'CREATE TABLE IF NOT EXISTS changes (cid TEXT PRIMARY KEY, '
      'kind TEXT NOT NULL, rid TEXT NOT NULL, hlc TEXT NOT NULL, '
      'device TEXT NOT NULL, ops TEXT NOT NULL, sent INTEGER NOT NULL)',
    );
    _db.execute(
      'CREATE INDEX IF NOT EXISTS changes_record ON changes (kind, rid)',
    );
    _db.execute('CREATE INDEX IF NOT EXISTS changes_time ON changes (hlc)');
    // changes the server did not let this account make; nothing is thrown away
    _db.execute(
      'CREATE TABLE IF NOT EXISTS refused '
      '(cid TEXT PRIMARY KEY, kind TEXT, rid TEXT, hlc TEXT, ops TEXT)',
    );
    if (local('crdt').isEmpty) _startHistory();
  }

  /// Gives the records of an older version their history. What the server
  /// already has becomes a seed, which any real change replaces; what was
  /// never sent is a change made at the time it was written.
  void _startHistory() => _transaction(() {
    final rows = _db.select(
      'SELECT r.kind, r.rid, r.data, r.deleted, r.updated, r.dirty, '
      'b.rid AS known FROM records r LEFT JOIN sync_base b '
      'ON b.kind = r.kind AND b.rid = r.rid ORDER BY r.updated, r.rowid',
    );
    var n = 0;
    for (final row in rows) {
      final kind = row['kind'] as String;
      if (_localKinds.contains(kind)) continue;
      final seed = row['known'] != null && row['dirty'] == 0;
      final hlc = seed
          ? Hlc.format(0, n++, device)
          : _stamp(DateTime.parse(row['updated'] as String));
      final data = (jsonDecode(row['data'] as String) as Map)
          .cast<String, Object?>();
      final ops = {
        for (final e in flatten(kind, data).entries) e.key: Op(e.value),
      };
      if (row['deleted'] == 1) {
        ops[deletedPath] = Op(true, base: [hlc]);
      }
      _insert(
        ChangeSet(
          cid: newId(),
          kind: kind,
          rid: row['rid'] as String,
          hlc: hlc,
          device: device,
          ops: ops,
        ),
        sent: seed,
      );
    }
    setLocal('crdt', '1');
  });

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
    if (_localKinds.contains(kind)) {
      _save(kind, rid, data, deleted: false);
      return;
    }
    _transaction(() {
      final changes = _changesOf(kind, rid);
      final now = merge(kind, rid, changes);
      final before = flatten(kind, now.data);
      // through JSON, so that equal values compare equal
      final after = flatten(
        kind,
        (jsonDecode(jsonEncode(data)) as Map).cast<String, Object?>(),
      );
      final ops = <String, Op>{
        for (final e in after.entries)
          if (!before.containsKey(e.key) ||
              canonicalJson(before[e.key]) != canonicalJson(e.value))
            e.key: Op(e.value, base: now.heads[e.key] ?? const []),
        for (final key in before.keys)
          if (!after.containsKey(key))
            key: Op(null, removed: true, base: now.heads[key] ?? const []),
      };
      if (now.deleted) {
        ops[deletedPath] = Op(false, base: now.heads[deletedPath] ?? const []);
      }
      if (ops.isNotEmpty) _write(kind, rid, ops, changes);
    });
  }

  /// Soft delete, so that the removal can be synchronised later.
  void delete(String kind, String rid) {
    if (_localKinds.contains(kind)) {
      _db.execute('UPDATE records SET deleted = 1 WHERE kind = ? AND rid = ?', [
        kind,
        rid,
      ]);
      return;
    }
    _transaction(() {
      final changes = _changesOf(kind, rid);
      if (changes.isEmpty) return;
      final now = merge(kind, rid, changes);
      if (now.deleted) return;
      // the removal names every value it has seen
      final seen = [for (final h in now.heads.values) ...h];
      _write(kind, rid, {deletedPath: Op(true, base: seen)}, changes);
    });
  }

  void undelete(String kind, String rid) => _transaction(() {
    final changes = _changesOf(kind, rid);
    final now = merge(kind, rid, changes);
    if (!now.deleted) return;
    _write(kind, rid, {
      deletedPath: Op(false, base: now.heads[deletedPath] ?? const []),
    }, changes);
  });

  void _write(
    String kind,
    String rid,
    Map<String, Op> ops,
    List<ChangeSet> earlier,
  ) {
    final change = ChangeSet(
      cid: newId(),
      kind: kind,
      rid: rid,
      hlc: _stamp(DateTime.now()),
      device: device,
      ops: ops,
    );
    _insert(change, sent: false);
    _materialise(kind, rid, [...earlier, change]);
  }

  /// The decoded records of each kind, kept until the database changes.
  final _decoded = <String, Map<String, Map<String, Object?>>>{};
  (int, int)? _decodedAt;

  /// Grows with every write of this connection or of another one.
  (int, int) get _version {
    final row = _db
        .select(
          'SELECT total_changes() AS own, data_version AS other '
          'FROM pragma_data_version',
        )
        .first;
    return (row['own'] as int, row['other'] as int);
  }

  /// Read only. The same object comes back as long as nothing was written, so
  /// that callers can keep what they made of it.
  Map<String, Map<String, Object?>> all(String kind) {
    final version = _version;
    if (version != _decodedAt) {
      _decoded.clear();
      _decodedAt = version;
    }
    return _decoded[kind] ??= Map.unmodifiable({
      for (final row in _db.select(
        'SELECT rid, data FROM records WHERE kind = ? AND deleted = 0',
        [kind],
      ))
        row['rid'] as String: Map<String, Object?>.unmodifiable(
          jsonDecode(row['data'] as String) as Map,
        ),
    });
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
        copy.execute('DELETE FROM changes');
        copy.execute('DELETE FROM refused');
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
    final source = sqlite3.open(from, mode: OpenMode.readOnly);
    try {
      final wanted = {
        for (final r in source.select(
          'SELECT kind, rid, data FROM records WHERE deleted = 0',
        ))
          (r['kind'] as String, r['rid'] as String):
              (jsonDecode(r['data'] as String) as Map).cast<String, Object?>(),
      };
      // as new changes, so that the other devices get the restored state too
      _transaction(() {
        for (final r in _db.select(
          'SELECT kind, rid FROM records WHERE deleted = 0',
        )) {
          final key = (r['kind'] as String, r['rid'] as String);
          if (!wanted.containsKey(key)) delete(key.$1, key.$2);
        }
        for (final e in wanted.entries) {
          put(e.key.$1, e.key.$2, e.value);
        }
      });
    } finally {
      source.close();
    }
  }

  /// Tries the backup at [from] on an empty database kept in memory, and
  /// returns how many records came back. Nothing of this device is touched.
  static int tryBackup(String from) {
    final trial = Store.memory();
    trial.restore(from);
    return trial._db
            .select('SELECT COUNT(*) AS n FROM records WHERE deleted = 0')
            .single['n']
        as int;
  }

  /// Removes every record and picture of this device, keeping its settings.
  /// The database and the pictures from before stay next to it.
  void wipe() {
    backup('before-wipe.db');
    _transaction(() {
      _db.execute(
        'DELETE FROM records WHERE kind NOT IN '
        '(${_localKinds.map((_) => '?').join(',')})',
        _localKinds.toList(),
      );
      for (final table in ['changes', 'sync_base', 'refused']) {
        _db.execute('DELETE FROM $table');
      }
      _db.execute("DELETE FROM local WHERE key IN ('cursor', 'imported')");
    });
    final dir = photoDir;
    if (dir == null) return;
    final photos = Directory(dir);
    if (!photos.existsSync()) return;
    final old = Directory('$dir-before-wipe');
    if (old.existsSync()) old.deleteSync(recursive: true);
    photos.renameSync(old.path);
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

  /// Another server or account: the whole history has to go there.
  void forgetServer() {
    _db.execute("DELETE FROM local WHERE key IN ('cursor', 'imported')");
    _db.execute('UPDATE changes SET sent = 0');
  }

  StoredRecord? record(String kind, String rid) {
    final r = _db.select(
      'SELECT data, deleted FROM records WHERE kind = ? AND rid = ?',
      [kind, rid],
    ).firstOrNull;
    return r == null
        ? null
        : StoredRecord(
            data: (jsonDecode(r['data'] as String) as Map)
                .cast<String, Object?>(),
            deleted: r['deleted'] == 1,
          );
  }

  /// The random mark of this device.
  String get device {
    var id = local('device');
    if (id.isEmpty) setLocal('device', id = newId());
    return id;
  }

  /// Not yet on the server, oldest first.
  List<ChangeSet> unsent() => _changes('WHERE sent = 0 ORDER BY hlc', const []);

  void markSent(String cid) =>
      _db.execute('UPDATE changes SET sent = 1 WHERE cid = ?', [cid]);

  /// Removes from this device what its account may no longer see. Changes not
  /// sent yet stay.
  void purge(List<String> kinds) => _transaction(() {
    for (final kind in kinds) {
      _db.execute('DELETE FROM changes WHERE kind = ? AND sent = 1', [kind]);
      _db.execute(
        'DELETE FROM records WHERE kind = ? AND rid NOT IN '
        '(SELECT rid FROM changes WHERE kind = ?)',
        [kind, kind],
      );
    }
  });

  /// Takes back a change of this device which the account may not make.
  void refuse(ChangeSet c) => _transaction(() {
    _db.execute(
      'INSERT OR REPLACE INTO refused (cid, kind, rid, hlc, ops) '
      'VALUES (?, ?, ?, ?, ?)',
      [c.cid, c.kind, c.rid, c.hlc, jsonEncode(c.toJson()['ops'])],
    );
    _db.execute('DELETE FROM changes WHERE cid = ?', [c.cid]);
    final left = _changesOf(c.kind, c.rid);
    if (left.isEmpty) {
      _db.execute('DELETE FROM records WHERE kind = ? AND rid = ?', [
        c.kind,
        c.rid,
      ]);
    } else {
      _materialise(c.kind, c.rid, left);
    }
  });

  /// Takes change sets of the server or of the import and rebuilds the records
  /// they touch. Known ones are only marked as being there. Returns how many
  /// were new and the conflicts that appeared.
  ({int added, List<Conflict> conflicts}) receive(
    Iterable<ChangeSet> incoming, {
    required bool onServer,
  }) {
    var added = 0;
    final fresh = <Conflict>[];
    _transaction(() {
      final touched = <(String, String), Set<String>>{};
      var latest = local('hlc');
      for (final change in incoming) {
        if (_db.select('SELECT 1 FROM changes WHERE cid = ?', [
          change.cid,
        ]).isNotEmpty) {
          if (onServer) markSent(change.cid);
          continue;
        }
        final key = (change.kind, change.rid);
        touched.putIfAbsent(
          key,
          () => {
            for (final c in merge(
              key.$1,
              key.$2,
              _changesOf(key.$1, key.$2),
            ).conflicts)
              c.key,
          },
        );
        _insert(change, sent: onServer);
        added++;
        if (change.hlc.compareTo(latest) > 0) latest = change.hlc;
      }
      if (latest.isNotEmpty) setLocal('hlc', latest);
      for (final MapEntry(key: (kind, rid), value: known) in touched.entries) {
        final merged = _materialise(kind, rid, _changesOf(kind, rid));
        fresh.addAll(merged.conflicts.where((c) => !known.contains(c.key)));
      }
    });
    return (added: added, conflicts: fresh);
  }

  /// Every field still waiting for a look.
  List<Conflict> conflicts() => [
    for (final r in _db.select(
      'SELECT kind, rid FROM changes GROUP BY kind, rid '
      'HAVING COUNT(DISTINCT device) > 1',
    ))
      ...merge(
        r['kind'] as String,
        r['rid'] as String,
        _changesOf(r['kind'] as String, r['rid'] as String),
      ).conflicts,
  ];

  /// Gives the field the chosen [version] and closes the question everywhere.
  void resolve(Conflict c, Version version) => _transaction(() {
    final changes = _changesOf(c.kind, c.rid);
    final heads = merge(c.kind, c.rid, changes).heads[c.path] ?? const [];
    _write(c.kind, c.rid, {
      c.path: Op(version.value, removed: version.removed, base: heads),
    }, changes);
  });

  /// The newest changes first, seeds left out.
  List<ChangeSet> history([int limit = 100]) => _changes(
    "WHERE hlc > '0000000000001' ORDER BY hlc DESC LIMIT ?",
    [limit],
  );

  List<ChangeSet> _changesOf(String kind, String rid) =>
      _changes('WHERE kind = ? AND rid = ?', [kind, rid]);

  List<ChangeSet> _changes(String where, List<Object?> args) => [
    for (final r in _db.select(
      'SELECT cid, kind, rid, hlc, device, ops FROM changes $where',
      args,
    ))
      ChangeSet.fromJson({
        'cid': r['cid'],
        'kind': r['kind'],
        'rid': r['rid'],
        'hlc': r['hlc'],
        'device': r['device'],
        'ops': jsonDecode(r['ops'] as String),
      }),
  ];

  void _insert(ChangeSet c, {required bool sent}) => _db.execute(
    'INSERT INTO changes (cid, kind, rid, hlc, device, ops, sent) '
    'VALUES (?, ?, ?, ?, ?, ?, ?)',
    [
      c.cid,
      c.kind,
      c.rid,
      c.hlc,
      c.device,
      jsonEncode(c.toJson()['ops']),
      sent ? 1 : 0,
    ],
  );

  Merged _materialise(String kind, String rid, List<ChangeSet> changes) {
    final merged = merge(kind, rid, changes);
    _save(kind, rid, merged.data, deleted: merged.deleted);
    return merged;
  }

  void _save(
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

  String _stamp(DateTime at) {
    final next = Hlc.next(local('hlc'), at.millisecondsSinceEpoch, device);
    setLocal('hlc', next);
    return next;
  }

  var _depth = 0;

  T _transaction<T>(T Function() action) {
    if (_depth > 0) return action();
    _db.execute('BEGIN');
    _depth++;
    try {
      final result = action();
      _db.execute('COMMIT');
      return result;
    } catch (_) {
      _db.execute('ROLLBACK');
      // what was read inside the transaction never happened
      _decodedAt = null;
      rethrow;
    } finally {
      _depth--;
    }
  }

  void close() => _db.close();

  String _now() => DateTime.now().toUtc().toIso8601String();
}

class StoredRecord {
  const StoredRecord({required this.data, required this.deleted});

  final Map<String, Object?> data;
  final bool deleted;
}
