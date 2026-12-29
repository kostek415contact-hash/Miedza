import 'dart:convert';
import 'dart:io';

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

const _records = '/api/collections/records/records';
const _users = '/api/collections/users';

/// How many records went each way. [conflicts] were changed on both sides.
class SyncResult {
  int sent = 0, received = 0, conflicts = 0;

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

  /// Everything changed since the last time, ordered by time and id.
  Future<void> _pull(SyncResult result) async {
    while (true) {
      final cursor = _store.local('cursor').split('|');
      final r = await _call(
        'GET',
        _records,
        query: {
          'perPage': '200',
          'skipTotal': '1',
          'sort': 'updated,id',
          if (cursor.length == 2)
            'filter':
                '(updated>${_quoted(cursor[0])} || '
                '(updated=${_quoted(cursor[0])} && id>${_quoted(cursor[1])}))',
        },
      );
      final items = (r['items'] as List).cast<Map<String, Object?>>();
      if (items.isEmpty) return;
      _dailyBackup();
      for (final item in items) {
        _take(item, result);
      }
      final last = items.last;
      _store.setLocal('cursor', '${last['updated']}|${last['id']}');
    }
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

  /// Joins one record of the server with the local one.
  void _take(Map<String, Object?> remote, SyncResult result) {
    final kind = remote['kind'] as String, rid = remote['rid'] as String;
    if (!syncedKinds.contains(kind)) return;
    final id = remote['id'] as String;
    final rev = (remote['rev'] as num).toInt();
    final base = _store.base(kind, rid);
    if (base != null && rev <= base.rev) return; // already known
    final data = (remote['data'] as Map).cast<String, Object?>();
    final deleted = remote['deleted'] == true;
    final local = _store.record(kind, rid);
    _store.setBase(kind, rid, id, rev);
    if (local != null && local.dirty) {
      if (local.deleted == deleted && _same(local.data, data)) {
        _store.markSent(kind, rid, local.rev);
        return;
      }
      // an edit wins over a removal made elsewhere and is sent again
      if (deleted && !local.deleted) return;
      if (!local.deleted) {
        // changed on both: the server wins, this device keeps a copy
        if (result.conflicts == 0) _store.backup('before-conflict.db');
        result.conflicts++;
      }
    }
    _store.receive(kind, rid, data, deleted: deleted);
    result.received++;
  }

  /// Equal whatever the order of the keys.
  static bool _same(Object? a, Object? b) =>
      jsonEncode(_sorted(a)) == jsonEncode(_sorted(b));

  static Object? _sorted(Object? v) => v is Map
      ? {
          for (final k in v.keys.cast<String>().toList()..sort())
            k: _sorted(v[k]),
        }
      : v is List
      ? [for (final x in v) _sorted(x)]
      : v;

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

  Future<void> _push(SyncResult result) async {
    for (final doc in _store.unsent()) {
      if (!syncedKinds.contains(doc.kind)) continue;
      final base = _store.base(doc.kind, doc.rid);
      if (base == null && doc.deleted) {
        _store.markSent(doc.kind, doc.rid, doc.rev);
        continue;
      }
      final rev = (base?.rev ?? 0) + 1;
      final body = {'data': doc.data, 'deleted': doc.deleted, 'rev': rev};
      try {
        final r = base == null
            ? await _call(
                'POST',
                _records,
                body: {...body, 'kind': doc.kind, 'rid': doc.rid},
              )
            : await _call('PATCH', '$_records/${base.id}', body: body);
        _store.setBase(doc.kind, doc.rid, r['id'] as String, rev);
        _store.markSent(doc.kind, doc.rid, doc.rev);
        result.sent++;
      } on ServerException catch (e) {
        if (![400, 404].contains(e.status)) rethrow;
        // another device was faster: join its version, send the rest next time
        final r = await _call(
          'GET',
          _records,
          query: {
            'filter': 'kind=${_quoted(doc.kind)} && rid=${_quoted(doc.rid)}',
          },
        );
        final found = (r['items'] as List).cast<Map<String, Object?>>();
        if (found.isEmpty) rethrow;
        _take(found.first, result);
      }
    }
  }
}
