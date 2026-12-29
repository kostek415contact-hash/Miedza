import 'dart:io';

import '../domain/crdt.dart';
import 'farm.dart';
import 'server_api.dart';
import 'store.dart';

/// Settings stay on their device.
const syncedKinds = {
  'parcel',
  'crop',
  'treatment',
  'fertilisation',
  'work',
  'other_use',
  'soil_test',
  'rotation_rule',
  'fert_plan',
  'photo',
  'declaration',
  'certificate',
  'animal_event',
  'building',
  'animal',
  'vet_treatment',
  'document',
  'machine',
  'note',
};

/// Records which may have a file beside them.
const _withFiles = ['photo', 'document', 'note'];

const _photos = '/api/collections/photos/records';

const _changes = '/api/collections/changes/records';

/// Where older versions kept whole records; only read, once.
const _records = '/api/collections/records/records';
const _users = '/api/collections/users';

/// How many changes went each way. [conflicts] are new fields to check.
class SyncResult {
  int sent = 0, received = 0, conflicts = 0;

  /// Another device's clock is far ahead.
  bool clockAhead = false;

  /// Pictures that could not be exchanged this time.
  int photosFailed = 0;
}

/// Exchanges the records of one [Farm] with the server.
class Sync {
  Sync(this.farm);

  final Farm farm;
  Store get _store => farm.store;

  String get server => _store.local('server');
  String get email => _store.local('email');
  String get token => _store.local('token');
  bool get loggedIn => _store.local('token').isNotEmpty;

  /// ISO time of the last complete exchange, empty before the first.
  String get lastSync => _store.local('last');

  Future<void> login(String address, String email, String password) async {
    final url = normalizeServer(address);
    final r = await callServer(
      url,
      'POST',
      '$_users/auth-with-password',
      body: {'identity': email.trim(), 'password': password},
    );
    final account = '$url ${(r['record'] as Map)['id']}';
    if (_store.local('account') != account) {
      _store.forgetServer();
      _store.setLocal('account', account);
      _store.setLocal('last', '');
    }
    _store.setLocal('server', url);
    _store.setLocal('email', email.trim());
    _store.setLocal('token', r['token'] as String);
  }

  /// Works only while the server has no account at all.
  Future<void> createAccount(
    String address,
    String email,
    String password,
  ) async {
    await callServer(
      normalizeServer(address),
      'POST',
      '$_users/records',
      body: {
        'email': email.trim(),
        'password': password,
        'passwordConfirm': password,
      },
    );
    await login(address, email, password);
  }

  void logout() => _store.setLocal('token', '');

  Future<SyncResult>? _running;

  /// Null when not logged in. A call during an exchange joins it.
  Future<SyncResult?> run() async {
    if (!loggedIn) return null;
    return _running ??= _exchange().whenComplete(() => _running = null);
  }

  Future<SyncResult> _exchange() async {
    try {
      final auth = await _call('POST', '$_users/auth-refresh');
      _store.setLocal('token', auth['token'] as String);
      final result = SyncResult();
      // an older version skipped the kinds it did not know: read all again
      final kinds = syncedKinds.join(',');
      if (_store.local('kinds') != kinds) {
        _store.setLocal('cursor', '');
        _store.setLocal('kinds', kinds);
      }
      try {
        await _import(result);
        await _pull(result);
        _keepReferenced();
        await _push(result);
        await _syncPhotos(result);
        _store.setLocal('last', DateTime.now().toIso8601String());
      } finally {
        if (result.received > 0) farm.reload();
      }
      return result;
    } on ServerException catch (e) {
      if (e.status == 401) logout();
      rethrow;
    }
  }

  Future<Map<String, Object?>> _call(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) => callServer(
    server,
    method,
    path,
    token: _store.local('token'),
    query: query,
    body: body,
  );

  static String _quoted(String s) => '"${s.replaceAll('"', '')}"';

  /// Records which older versions left on the server become changes, the same
  /// ones on every device, so they reach the history only once.
  Future<void> _import(SyncResult result) async {
    if (_store.local('imported') == '1') return;
    final found = <ChangeSet>[];
    for (var page = 1; ; page++) {
      final r = await _call(
        'GET',
        _records,
        query: {
          'perPage': '200',
          'page': '$page',
          'skipTotal': '1',
          'sort': 'updated,id',
        },
      );
      final items = (r['items'] as List).cast<Map<String, Object?>>();
      for (final item in items) {
        final kind = item['kind'] as String;
        if (!syncedKinds.contains(kind)) continue;
        final at = DateTime.tryParse('${item['updated']}');
        final hlc = Hlc.format(at?.millisecondsSinceEpoch ?? 1, 0, 'legacy');
        final data = (item['data'] as Map).cast<String, Object?>();
        found.add(
          ChangeSet(
            cid: 'm${item['id']}',
            kind: kind,
            rid: item['rid'] as String,
            hlc: hlc,
            device: 'legacy',
            ops: {
              for (final e in flatten(kind, data).entries) e.key: Op(e.value),
              if (item['deleted'] == true) deletedPath: Op(true, base: [hlc]),
            },
          ),
        );
      }
      if (items.length < 200) break;
    }
    // what is there already must not come back as unsent
    final there = <ChangeSet>[];
    await _fetch('', (items) => there.addAll(items));
    _dailyBackup();
    _take([...there], result, onServer: true);
    _take(found, result, onServer: false);
    _store.setLocal('imported', '1');
  }

  /// Change sets the server got since [cursor], in its order. Returns the new
  /// cursor.
  Future<String> _fetch(
    String cursor,
    void Function(List<ChangeSet>) take,
  ) async {
    var at = cursor, id = '';
    while (true) {
      final r = await _call(
        'GET',
        _changes,
        query: {
          'perPage': '200',
          'skipTotal': '1',
          'sort': 'created,id',
          if (at.isNotEmpty)
            'filter': id.isEmpty
                ? 'created>=${_quoted(at)}'
                : '(created>${_quoted(at)} || '
                      '(created=${_quoted(at)} && id>${_quoted(id)}))',
        },
      );
      final items = (r['items'] as List).cast<Map<String, Object?>>();
      if (items.isEmpty) return at;
      take([
        for (final x in items)
          if (syncedKinds.contains(x['kind'])) ChangeSet.fromJson(x),
      ]);
      at = '${items.last['created']}';
      id = '${items.last['id']}';
      if (items.length < 200) return at;
    }
  }

  void _take(
    List<ChangeSet> changes,
    SyncResult result, {
    required bool onServer,
  }) {
    final taken = _store.receive(changes, onServer: onServer);
    if (onServer) result.received += taken.added;
    result.conflicts += taken.conflicts.length;
    final limit = DateTime.now()
        .add(const Duration(minutes: 10))
        .millisecondsSinceEpoch;
    if (changes.any((c) => Hlc.millis(c.hlc) > limit)) result.clockAhead = true;
  }

  /// Everything the server got since the last time. It is read whole before
  /// anything is merged, so no record is seen half made.
  Future<void> _pull(SyncResult result) async {
    final all = <ChangeSet>[];
    final cursor = await _fetch(_store.local('cursor'), all.addAll);
    if (all.isNotEmpty) {
      _dailyBackup();
      _take(all, result, onServer: true);
    }
    _store.setLocal('cursor', cursor);
  }

  /// One copy a day before data from the server goes in; a week is kept.
  void _dailyBackup() {
    final path = _store.path;
    if (path == null) return;
    final day = DateTime.now().toIso8601String().substring(0, 10);
    final dir = File(path).parent;
    final name = 'sync-$day.db';
    if (File('${dir.path}/$name').existsSync()) return;
    _store.backup(name);
    final old = [
      for (final f in dir.listSync().whereType<File>())
        if (RegExp(r'sync-\d{4}-\d{2}-\d{2}\.db$').hasMatch(f.path)) f,
    ]..sort((a, b) => b.path.compareTo(a.path));
    for (final f in old.skip(7)) {
      f.deleteSync();
    }
  }

  /// Sends the pictures the server lacks, fetches the missing ones and
  /// removes those whose photo was deleted. A failure here does not stop the
  /// records.
  Future<void> _syncPhotos(SyncResult result) async {
    final dir = _store.photoDir;
    if (dir == null) return;
    final remote = <String, (String, String)>{};
    try {
      for (var page = 1; ; page++) {
        final r = await _call(
          'GET',
          _photos,
          query: {'perPage': '200', 'page': '$page', 'skipTotal': '1'},
        );
        final items = (r['items'] as List).cast<Map<String, Object?>>();
        for (final x in items) {
          remote[x['rid'] as String] = (x['id'] as String, x['file'] as String);
        }
        if (items.length < 200) break;
      }
    } on ServerException catch (e) {
      // the server has not taken the update with photos yet
      if (e.status != 404) result.photosFailed++;
      return;
    }
    String? fileToken;
    var changed = false;
    for (final MapEntry(key: id, value: file) in farm.files.entries) {
      final there = remote[id];
      try {
        if (there == null && file.existsSync()) {
          await uploadFile(
            server,
            _photos,
            _store.local('token'),
            {'rid': id},
            file.uri.pathSegments.last,
            file.readAsBytesSync(),
          );
        } else if (there != null && !file.existsSync()) {
          fileToken ??=
              (await _call('POST', '/api/files/token'))['token'] as String;
          final bytes = await downloadFile(
            server,
            '/api/files/photos/${there.$1}/${there.$2}',
            fileToken,
          );
          file.parent.createSync(recursive: true);
          // a broken download must not look like a picture
          File('${file.path}.part')
            ..writeAsBytesSync(bytes, flush: true)
            ..renameSync(file.path);
          changed = true;
        }
      } catch (_) {
        result.photosFailed++;
      }
    }
    for (final MapEntry(key: rid, value: there) in remote.entries) {
      if (!_removed(rid)) continue;
      try {
        await _call('DELETE', '$_photos/${there.$1}');
      } catch (_) {
        result.photosFailed++;
      }
    }
    // a photo removed elsewhere leaves no file here
    final folder = Directory(dir);
    if (folder.existsSync()) {
      for (final f in folder.listSync().whereType<File>()) {
        final id = f.uri.pathSegments.last.split('.').first;
        if (_removed(id)) f.deleteSync();
      }
    }
    if (changed) farm.reload();
  }

  bool _removed(String id) =>
      _withFiles.any((kind) => _store.record(kind, id)?.deleted == true);

  /// Another device may have removed what a record here still points to.
  void _keepReferenced() {
    for (final crop in farm.crops) {
      for (final part in crop.parts) {
        _store.undelete('parcel', part.parcelId);
      }
    }
    for (final id in [
      for (final x in farm.treatments) x.cropId,
      for (final f in farm.fertilisations) f.cropId,
    ]) {
      _store.undelete('crop', id);
    }
  }

  /// Sends the waiting changes, many in one request. The server only adds, so
  /// sending one twice cannot harm anything.
  Future<void> _push(SyncResult result) async {
    final author = _store.local('account').split(' ').last;
    final waiting = [
      for (final c in _store.unsent())
        if (syncedKinds.contains(c.kind)) c,
    ];
    for (var i = 0; i < waiting.length; i += 50) {
      final part = waiting.skip(i).take(50).toList();
      try {
        await _call(
          'POST',
          '/api/batch',
          body: {
            'requests': [
              for (final c in part)
                {
                  'method': 'POST',
                  'url': _changes,
                  'body': {...c.toJson(), 'author': author},
                },
            ],
          },
        );
        for (final c in part) {
          _store.markSent(c.cid);
        }
      } on ServerException catch (e) {
        if (![400, 403].contains(e.status)) rethrow;
        // one of them is there already, or batches are off: one by one
        for (final c in part) {
          await _send(c, author);
        }
      }
      result.sent += part.length;
    }
  }

  Future<void> _send(ChangeSet c, String author) async {
    try {
      await _call('POST', _changes, body: {...c.toJson(), 'author': author});
    } on ServerException catch (e) {
      if (e.status != 400) rethrow;
      final r = await _call(
        'GET',
        _changes,
        query: {'filter': 'cid=${_quoted(c.cid)}'},
      );
      if ((r['items'] as List).isEmpty) rethrow;
    }
    _store.markSent(c.cid);
  }
}
