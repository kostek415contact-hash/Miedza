import 'package:crypto/crypto.dart';

import 'dart:math';
import 'dart:convert';
import 'dart:async';
import 'dart:io';

import '../../domain/system/crdt.dart';
import '../../version.dart';
import '../device/device_security.dart';
import '../core/farm.dart';
import 'server_api.dart';
import '../core/store.dart';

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
  'application',
  'certificate',
  'animal_event',
  'building',
  'animal',
  'vet_treatment',
  'herd_rule',
  'feeding',
  'document',
  'machine',
  'note',
  'preset',
};

/// Records which may have a file beside them.
const _withFiles = ['photo', 'document', 'note'];

const _photos = '/api/collections/photos/records';

const _changes = '/api/collections/changes/records';

/// Where older versions kept whole records; only read, once.
const _records = '/api/collections/records/records';
const _users = '/api/collections/users';
const _devices = '/api/collections/devices/records';
const _grants = '/api/collections/grants/records';

/// Roles the server knows without grants.
const fixedRoles = ['owner', 'viewer', 'blocked'];

/// What a role may be allowed to add, by the area of the app.
/// How far a role gets into an area.
enum Level { none, view, edit, delete }

/// The grants which give [level] in [area]. Invoices are seen through
/// "_money", kept from before the levels.
Set<String> levelKinds(String area, Level level) => {
  for (final kind in roleAreas[area]!) ...[
    if (level.index >= Level.view.index)
      kind == 'document' ? '_money' : 'v:$kind',
    if (level.index >= Level.edit.index) kind,
    if (level == Level.delete) 'd:$kind',
  ],
};

Level levelOf(String area, Set<String> kinds) {
  final own = roleAreas[area]!;
  final edits = own.any(kinds.contains);
  if (own.any((k) => kinds.contains('d:$k')) ||
      edits && kinds.contains('_delete')) {
    return Level.delete;
  }
  if (edits) return Level.edit;
  return own.any((k) => kinds.contains(k == 'document' ? '_money' : 'v:$k'))
      ? Level.view
      : Level.none;
}

/// What the server is told about a grant.
Map<String, String> _grantRow(String role, String kind) => {
  'role': role,
  'kind': kind,
  if (kind.startsWith('v:')) 'sees': kind.substring(2),
  if (kind == '_money') 'sees': 'document',
  if (kind.startsWith('d:')) 'removes': kind.substring(2),
};

const roleAreas = <String, List<String>>{
  'field': ['treatment', 'fertilisation', 'work', 'other_use', 'preset'],
  'animals': [
    'animal',
    'animal_event',
    'vet_treatment',
    'herd_rule',
    'feeding',
  ],
  'buildings': ['building'],
  'parcels': ['parcel', 'crop'],
  'plans': ['fert_plan', 'rotation_rule', 'soil_test'],
  'media': ['photo', 'note'],
  'papers': ['document'],
  'machines': ['machine'],
  'farm': ['declaration', 'certificate', 'application'],
};

bool validRoleName(String name) =>
    name.trim().length >= 2 &&
    name.trim().length <= 30 &&
    !name.contains('"') &&
    !name.contains(r'\') &&
    !fixedRoles.contains(name.trim().toLowerCase());

class Account {
  const Account(this.id, this.email, this.role, this.current);

  final String id, email, role;
  final bool current;
}

/// The shortest password a new or changed account may have.
const minPassword = 8;

class SyncDevice {
  const SyncDevice(
    this.id,
    this.name,
    this.seen,
    this.current, {
    this.version = '',
  });

  /// [version] of the app, empty from before 0.47.
  final String id, name, seen, version;
  final bool current;
}

/// How many changes went each way. [conflicts] are new fields to check.
class SyncResult {
  int sent = 0, received = 0, conflicts = 0;

  /// Changes taken back because the account may not make them.
  int refused = 0;

  /// Another device's clock is far ahead.
  bool clockAhead = false;

  /// Pictures that could not be exchanged this time.
  int photosFailed = 0;
}

/// Exchanges the records of one [Farm] with the server.
class Sync {
  Sync(this.farm, {this.security = const DeviceSecurity()});

  final DeviceSecurity security;

  /// The token in clear, only in memory. Stored it is sealed.
  String _opened = '', _openedFrom = '';

  final Farm farm;
  Store get _store => farm.store;

  /// The address at home.
  String get home => _store.local('server');

  /// The address used outside home, through a VPN. Empty when there is none.
  String get away => _store.local('server_away');

  /// The one in use: [away] when the last exchange did not reach [home].
  String get server =>
      _store.local('via') == 'away' && away.isNotEmpty ? away : home;

  bool get onTheWay => server != home;

  /// Throws FormatException like the address at login.
  void setAway(String address) {
    _store.setLocal(
      'server_away',
      address.trim().isEmpty ? '' : normalizeServer(address),
    );
    _store.setLocal('via', '');
  }

  /// Pictures and scans wait until the server is reached from home.
  bool get photosAtHome => _store.local('photos_home') == '1';
  set photosAtHome(bool value) =>
      _store.setLocal('photos_home', value ? '1' : '');

  Future<void> _chooseAddress() async {
    if (away.isEmpty) return _store.setLocal('via', '');
    try {
      await callServer(
        home,
        'GET',
        '/api/health',
      ).timeout(const Duration(seconds: 4));
      _store.setLocal('via', '');
    } catch (_) {
      _store.setLocal('via', 'away');
    }
  }

  String get email => _store.local('email');

  /// Empty or `owner` may do everything, `viewer` only reads, any other role
  /// what its grants say.
  String get role => _store.local('role');
  bool get isOwner => role.isEmpty || role == 'owner';

  void _keepRole(Map<String, Object?> answer) => _store.setLocal(
    'role',
    (answer['record'] as Map?)?['role'] as String? ?? '',
  );

  /// Empty until [unlock] has read a sealed one.
  String get token {
    final stored = _store.local('token');
    if (!DeviceSecurity.isSealed(stored)) return stored;
    return stored == _openedFrom ? _opened : '';
  }

  bool get loggedIn => _store.local('token').isNotEmpty;

  Future<void> _keep(String token) async {
    // the same token is not written to the keyring at every exchange
    final before = _store.local('token');
    if (token == _opened &&
        before == _openedFrom &&
        DeviceSecurity.isSealed(before)) {
      return;
    }
    final stored = await security.seal(token, slot: 'sync-${_store.device}');
    _openedFrom = stored;
    _opened = token;
    _store.setLocal('token', stored);
  }

  /// Reads the sealed token and seals one left in clear by an older version.
  Future<void> unlock() async {
    final stored = _store.local('token');
    if (stored.isEmpty || stored == _openedFrom) return;
    if (!DeviceSecurity.isSealed(stored)) return _keep(stored);
    final opened = await security.open(stored);
    if (opened.isEmpty) {
      if (DeviceSecurity.canReturn(stored)) {
        throw const FormatException('sync.error.keyring');
      }
      return logout();
    }
    _openedFrom = stored;
    _opened = opened;
  }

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
    await _signedIn(url, email, r);
  }

  /// A new one-time code for letting another device in; returns its secret.
  /// Throws [ServerException] 404 on a server which cannot do that yet.
  Future<String> openPairing() async {
    await unlock();
    final secret = _random(32);
    await _call('POST', '$_pair/open', body: {'key': _hash(secret)});
    return secret;
  }

  /// The name of the device which asks to be let in with [secret], or null
  /// while none does. Throws [ServerException] 404 once the code is used up.
  Future<String?> pairingAsked(String secret) async {
    await unlock();
    final r = await _call('POST', '$_pair/state', body: {'key': _hash(secret)});
    return r['asked'] == true ? '${r['name']}' : null;
  }

  Future<void> answerPairing(String secret, {required bool yes}) async {
    await unlock();
    await _call(
      'POST',
      '$_pair/answer',
      body: {'key': _hash(secret), 'yes': yes},
    );
  }

  /// This device's side: asks to be let in with the [secret] of a scanned code
  /// until the other one answers. False when [wanted] gave up first; throws
  /// [ServerException] 404 when refused or the code is no longer good.
  Future<bool> joinByCode(
    String address,
    String email,
    String secret, {
    bool Function()? wanted,
    Duration every = const Duration(seconds: 2),
  }) async {
    final url = normalizeServer(address);
    final by = _random(16);
    final name =
        '${Platform.operatingSystem} · ${_store.device.substring(0, 4)}';
    while (wanted?.call() ?? true) {
      final r = await callServer(
        url,
        'POST',
        '$_pair/take',
        body: {'secret': secret, 'by': by, 'name': name},
      );
      if (r['token'] != null) {
        await _signedIn(url, email, r);
        return true;
      }
      await Future<void>.delayed(every);
    }
    return false;
  }

  static const _pair = '/api/miedza/pair';

  static String _random(int bytes) {
    final random = Random.secure();
    return base64Url.encode(List.generate(bytes, (_) => random.nextInt(256)));
  }

  static String _hash(String secret) =>
      sha256.convert(utf8.encode(secret)).toString();

  Future<void> _signedIn(
    String url,
    String email,
    Map<String, Object?> r,
  ) async {
    final account = '$url ${(r['record'] as Map)['id']}';
    if (_store.local('account') != account) {
      _store.forgetServer();
      _store.setLocal('account', account);
      _store.setLocal('server_away', '');
      _store.setLocal('wipe', '');
      _store.setLocal('last', '');
    }
    _store.setLocal('server', url);
    _store.setLocal('via', '');
    _store.setLocal('email', email.trim());
    _keepRole(r);
    await _keep(r['token'] as String);
  }

  /// Works only while the server has no account at all.
  Future<void> createAccount(
    String address,
    String email,
    String password,
  ) async {
    if (password.length < minPassword) {
      throw const FormatException('sync.error.password_short');
    }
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

  /// Logs in again at the address in use, for the same account.
  Future<void> renew(String password) async {
    final r = await callServer(
      server,
      'POST',
      '$_users/auth-with-password',
      body: {'identity': email, 'password': password},
    );
    _keepRole(r);
    await _keep(r['token'] as String);
  }

  void logout() {
    unawaited(security.forget(_store.local('token')));
    _store.setLocal('token', '');
    _opened = _openedFrom = '';
  }

  Future<SyncResult>? _running;

  /// Null when not logged in. A call during an exchange joins it.
  Future<SyncResult?> run() async {
    if (!loggedIn) return null;
    return _running ??= _exchange().whenComplete(() => _running = null);
  }

  String get _userId => _store.local('account').split(' ').last;

  /// A new password ends every session, so a lost phone is logged out.
  Future<void> changePassword(String old, String password) async {
    if (password.length < minPassword) {
      throw const FormatException('sync.error.password_short');
    }
    await unlock();
    await _call(
      'PATCH',
      '$_users/records/$_userId',
      body: {
        'oldPassword': old,
        'password': password,
        'passwordConfirm': password,
      },
    );
    await renew(password);
  }

  /// Removes the data from the server and from every device, after a copy on
  /// the server. Accounts, roles and devices stay.
  Future<void> wipe(String password) async {
    await unlock();
    const path = '/api/miedza/wipe';
    await _call('POST', path, body: {'password': password, 'check': true});
    final before = (await serverStatus())['at'];
    await serverAction('snapshot');
    var copied = false;
    for (var i = 0; i < 60 && !copied; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      try {
        final now = await serverStatus();
        if (now['at'] == before) continue;
        if ('${now['last']}'.contains('snapshot failed')) break;
        copied = '${now['last']}'.contains('snapshot ok');
      } on ServerException {
        // the server stops for a moment to make the copy
      } on IOException {
        // as above
      }
    }
    if (!copied) throw const FormatException('wipe.no_copy');
    // an exchange under way would send the data again
    try {
      await _running;
    } catch (_) {
      // the next exchange tells what is wrong
    }
    await _call('POST', path, body: {'password': password});
    await run();
  }

  /// Another device, or this one, emptied the server, or a copy from before
  /// that came back: start again from what the server has.
  Future<void> _followWipes() async {
    String latest;
    try {
      final r = await _call(
        'GET',
        '/api/collections/wipes/records',
        query: {'perPage': '1', 'sort': '-created', 'skipTotal': '1'},
      );
      final items = r['items'] as List;
      latest = items.isEmpty ? 'none' : (items.first as Map)['id'] as String;
    } on ServerException catch (e) {
      if (e.status == 404) return;
      rethrow;
    }
    var known = _store.local('wipe');
    // a device which has not synchronised yet keeps what it has
    if (known.isEmpty) known = lastSync.isEmpty ? latest : 'none';
    if (known != latest) farm.wipe();
    _store.setLocal('wipe', latest);
  }

  /// The devices of this account, the last seen first.
  Future<List<SyncDevice>> devices() async {
    await unlock();
    final r = await _call(
      'GET',
      _devices,
      query: {'perPage': '50', 'sort': '-seen'},
    );
    return [
      for (final x in (r['items'] as List).cast<Map<String, Object?>>())
        SyncDevice(
          x['id'] as String,
          x['name'] as String? ?? '',
          x['seen'] as String? ?? '',
          x['device'] == _store.device,
          version: x['version'] as String? ?? '',
        ),
    ];
  }

  /// Tells the server that this device still takes part. Not important enough
  /// to stop an exchange.
  Future<void> _announce() async {
    final body = {
      'device': _store.device,
      'name': '${Platform.operatingSystem} · ${_store.device.substring(0, 4)}',
      'seen': DateTime.now().toUtc().toIso8601String(),
      'version': appVersion,
      'author': _userId,
    };
    try {
      final r = await _call(
        'GET',
        _devices,
        query: {'filter': 'device=${_quoted(_store.device)}'},
      );
      final items = r['items'] as List;
      await (items.isEmpty
          ? _call('POST', _devices, body: body)
          : _call(
              'PATCH',
              '$_devices/${(items.first as Map)['id']}',
              body: body,
            ));
    } on ServerException {
      // an older server has no list of devices
    }
  }

  Future<SyncResult> _exchange() async {
    try {
      await unlock();
      if (!loggedIn) return SyncResult();
      await _chooseAddress();
      final auth = await _call('POST', '$_users/auth-refresh');
      _keepRole(auth);
      await _keep(auth['token'] as String);
      final result = SyncResult();
      // an older version skipped the kinds it did not know: read all again
      final kinds = syncedKinds.join(',');
      if (_store.local('kinds') != kinds) {
        _store.setLocal('cursor', '');
        _store.setLocal('kinds', kinds);
      }
      try {
        await _followWipes();
        await _rights();
        await _import(result);
        await _pull(result);
        // only the owner may bring a removed parcel or crop back
        if (isOwner) _keepReferenced();
        await _push(result);
        if (!photosAtHome || !onTheWay) await _syncPhotos(result);
        await _announce();
        _store.setLocal('last', DateTime.now().toIso8601String());
      } finally {
        if (result.received > 0 || result.refused > 0) farm.reload();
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
  }) =>
      callServer(server, method, path, token: token, query: query, body: body);

  /// State of the server and of its copies; only for the owner. "panel" is
  /// false on a server without the panel service.
  Future<Map<String, Object?>> serverStatus() async {
    await unlock();
    return _call('GET', '/api/miedza/status');
  }

  /// Asks the server for one of: status, backup, restart, update, system,
  /// pocketbase, undo, snapshot, restore (with [file] from the list of copies),
  /// keep and nightly (with [value]).
  Future<void> serverAction(String name, {String? file, String? value}) async {
    await unlock();
    await _call(
      'POST',
      '/api/miedza/action/$name',
      body: {'file': ?file, 'value': ?value},
    );
  }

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
        if (there == null && file.existsSync() && role != 'viewer') {
          await uploadFile(
            server,
            _photos,
            token,
            {'rid': id, if (_private(id)) 'private': 'true'},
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
      if (!isOwner || !_removed(rid)) continue;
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

  /// The scan of an invoice is hidden together with the invoice.
  bool _private(String id) => _store.record('document', id) != null;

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
        var sent = 0;
        for (final c in part) {
          if (await _send(c, author)) {
            sent++;
          } else {
            result.refused++;
          }
        }
        result.sent += sent;
        continue;
      }
      result.sent += part.length;
    }
  }

  /// False when the account may not make this change; it is then taken back.
  Future<bool> _send(ChangeSet c, String author) async {
    try {
      await _call('POST', _changes, body: {...c.toJson(), 'author': author});
    } on ServerException catch (e) {
      if (e.status != 400 && e.status != 403) rethrow;
      final r = await _call(
        'GET',
        _changes,
        query: {'filter': 'cid=${_quoted(c.cid)}'},
      );
      if ((r['items'] as List).isEmpty) {
        if (isOwner) rethrow;
        _store.refuse(c);
        return false;
      }
    }
    _store.markSent(c.cid);
    return true;
  }

  /// Learns what the role may do now. When that changed, everything is read
  /// again and what may no longer be seen leaves the device.
  Future<void> _rights() async {
    var now = '';
    if (!isOwner) {
      try {
        final kinds = [
          for (final x in await _grantRows(role)) x['kind'] as String,
        ]..sort();
        now = kinds.join(',');
      } on ServerException catch (e) {
        if (e.status != 404) rethrow;
      }
    }
    final seen = '$role $now';
    if (_store.local('rights') == seen) return;
    final before = _store.local('rights').isNotEmpty;
    _store.setLocal('grants', now);
    _store.setLocal('rights', seen);
    final hidden = [
      for (final kinds in roleAreas.values)
        for (final kind in kinds)
          if (!farm.sees(kind)) kind,
    ];
    if (hidden.contains('document')) {
      for (final file in farm.paperFiles) {
        if (file.existsSync()) file.deleteSync();
      }
    }
    _store.purge(hidden);
    if (before) _store.setLocal('cursor', '');
    farm.reload();
  }

  /// Accounts of the farm; only the owner gets more than the own one.
  Future<List<Account>> accounts() async {
    await unlock();
    final r = await _call('GET', '$_users/records', query: {'perPage': '50'});
    return [
      for (final x in (r['items'] as List).cast<Map<String, Object?>>())
        Account(
          x['id'] as String,
          x['email'] as String? ?? '',
          x['role'] as String? ?? '',
          x['id'] == _userId,
        ),
    ];
  }

  /// The roles with grants, each with the kinds it may add.
  Future<Map<String, Set<String>>> grants() async {
    final result = <String, Set<String>>{};
    for (final x in await _grantRows()) {
      result
          .putIfAbsent(x['role'] as String, () => {})
          .add(x['kind'] as String);
    }
    return result;
  }

  Future<List<Map<String, Object?>>> _grantRows([String? role]) async {
    await unlock();
    final r = await _call(
      'GET',
      _grants,
      query: {
        'perPage': '500',
        if (role != null) 'filter': 'role=${_quoted(role)}',
      },
    );
    return (r['items'] as List).cast<Map<String, Object?>>();
  }

  /// Creates or changes a role, all at once. No kinds removes it.
  Future<void> saveRole(String name, Set<String> kinds) async {
    if (!validRoleName(name)) {
      throw const FormatException('roles.bad_name');
    }
    final role = name.trim();
    final rows = await _grantRows(role);
    final had = {for (final x in rows) x['kind'] as String};
    final requests = [
      for (final x in rows)
        if (!kinds.contains(x['kind']))
          {'method': 'DELETE', 'url': '$_grants/${x['id']}'},
      for (final kind in kinds.difference(had))
        {'method': 'POST', 'url': _grants, 'body': _grantRow(role, kind)},
    ];
    if (requests.isEmpty) return;
    await _call('POST', '/api/batch', body: {'requests': requests});
  }

  Future<void> addAccount(String email, String password, String role) async {
    if (password.length < minPassword) {
      throw const FormatException('sync.error.password_short');
    }
    await unlock();
    await _call(
      'POST',
      '$_users/records',
      body: {
        'email': email.trim(),
        // so that the owner sees who the account belongs to
        'emailVisibility': true,
        'password': password,
        'passwordConfirm': password,
        'role': role,
      },
    );
  }

  Future<void> setRole(String id, String role) async {
    await unlock();
    await _call('PATCH', '$_users/records/$id', body: {'role': role});
  }
}
