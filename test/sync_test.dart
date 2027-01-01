import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/sync/live_updates.dart';
import 'package:miedza/data/sync/server_api.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/data/sync/sync.dart';
import 'package:miedza/domain/office/business.dart';
import 'package:miedza/domain/fields/photo.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

/// The parts of PocketBase that synchronisation uses, with the rules of
/// server/pb_migrations.
class FakeServer {
  late HttpServer _http;
  final records = <Map<String, Object?>>[];
  var _clock = 0;
  var accounts = 0;
  final photos = <String, (String, List<int>)>{}; // id to rid and content

  Future<void> _photo(HttpRequest q) async {
    final bytes = [await for (final chunk in q) ...chunk];
    Object answer = {};
    var status = 200;
    final last = q.uri.pathSegments.last;
    if (q.uri.path == '/api/files/token') {
      answer = {'token': 'f'};
    } else if (q.uri.path.startsWith('/api/files/photos/')) {
      final found = photos[q.uri.pathSegments[3]];
      if (found == null || q.uri.queryParameters['token'] != 'f') {
        status = 404;
      } else {
        q.response.add(found.$2);
        await q.response.close();
        return;
      }
    } else if (q.method == 'GET') {
      answer = {
        'items': [
          for (final e in photos.entries)
            {'id': e.key, 'rid': e.value.$1, 'file': '${e.value.$1}.jpg'},
        ],
      };
    } else if (q.method == 'DELETE') {
      photos.remove(last);
      status = 204;
    } else {
      // the file is the last part of the form
      final text = latin1.decode(bytes);
      final boundary = q.headers.contentType!.parameters['boundary']!;
      final rid = RegExp('name="rid"\r\n\r\n([^\r]+)').firstMatch(text)![1]!;
      final from = text.indexOf('\r\n\r\n', text.indexOf('name="file"')) + 4;
      final file = bytes.sublist(from, text.indexOf('\r\n--$boundary--'));
      // as PocketBase, which accepts only the types of the collection
      final start = latin1.decode(file.take(12).toList());
      final jpeg = start.startsWith('\xff\xd8\xff');
      if (!jpeg && !start.startsWith('%PDF') && !start.contains('ftyp')) {
        status = 400;
      } else {
        photos['p${photos.length}'] = (rid, file);
      }
    }
    q.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(answer))
      ..close();
  }

  final listeners = <HttpResponse>[];

  Future<String> start() async {
    _http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _http.listen(_handle);
    return 'http://127.0.0.1:${_http.port}';
  }

  Future<void> stop() => _http.close(force: true);

  final changes = <Map<String, Object?>>[];
  final devices = <Map<String, Object?>>[];

  void _add(Map<String, Object?> change) {
    final n = '${++_clock}'.padLeft(8, '0');
    changes.add({...change, 'id': 'c$n', 'created': n});
  }

  Future<void> _handle(HttpRequest q) async {
    if (q.uri.path == '/api/realtime' && q.method == 'GET') {
      q.response
        ..bufferOutput = false
        ..headers.contentType = ContentType('text', 'event-stream')
        ..write('event:PB_CONNECT\ndata:{"clientId":"c"}\n\n');
      listeners.add(q.response);
      await q.response.flush();
      return;
    }
    if (q.uri.path.startsWith('/api/collections/photos/') ||
        q.uri.path.startsWith('/api/files/')) {
      return _photo(q);
    }
    final text = await utf8.decodeStream(q);
    final body = text.isEmpty
        ? <String, Object?>{}
        : (jsonDecode(text) as Map).cast<String, Object?>();
    var status = 200;
    Object answer = <String, Object?>{};
    if (q.uri.path == '/api/realtime') {
      status = 204; // as PocketBase answers to a subscription
    } else if (q.uri.path.endsWith('/users/records')) {
      if (accounts > 0) status = 400;
      accounts++;
    } else if (q.uri.path.contains('/users/')) {
      answer = {
        'token': 't',
        'record': {'id': 'u1'},
      };
    } else if (q.uri.path == '/api/batch') {
      // all or nothing, as PocketBase
      final added = <Map<String, Object?>>[];
      for (final r in body['requests'] as List) {
        final change = ((r as Map)['body'] as Map).cast<String, Object?>();
        if (changes.any((c) => c['cid'] == change['cid'])) status = 400;
        added.add(change);
      }
      if (status == 200) {
        added.forEach(_add);
        answer = [for (final _ in added) {}];
      }
    } else if (q.uri.path.contains('/collections/wipes/')) {
      answer = {'items': []};
    } else if (q.uri.path.contains('/collections/devices/')) {
      if (q.method == 'POST') {
        devices.add({...body, 'id': 'd${devices.length}'});
      }
      final filter = q.uri.queryParameters['filter'] ?? '';
      answer = {
        'items': [
          for (final d in devices)
            if (filter.isEmpty || filter == 'device="${d['device']}"') d,
        ],
      };
    } else if (q.uri.path.contains('/collections/records/')) {
      answer = {'items': q.uri.queryParameters['page'] == '1' ? records : []};
    } else if (q.method == 'GET') {
      final filter = q.uri.queryParameters['filter'] ?? '';
      final values = [
        for (final m in RegExp('"([^"]*)"').allMatches(filter)) m[1]!,
      ];
      final items = changes.where((c) {
        if (filter.startsWith('cid=')) return c['cid'] == values[0];
        if (values.isEmpty) return true;
        final created = c['created'] as String;
        if (filter.startsWith('created>=')) {
          return created.compareTo(values[0]) >= 0;
        }
        return created.compareTo(values[0]) > 0 ||
            (created == values[1] &&
                (c['id'] as String).compareTo(values[2]) > 0);
      }).toList();
      answer = {'items': items.take(200).toList()};
    } else if (q.method == 'POST') {
      if (changes.any((c) => c['cid'] == body['cid'])) {
        status = 400;
      } else {
        _add(body);
      }
    }
    if ((q.uri.path == '/api/batch' || q.uri.path.contains('/changes/')) &&
        q.method == 'POST' &&
        status == 200) {
      for (final l in listeners) {
        l.write('event:changes/*\ndata:{}\n\n');
        await l.flush();
      }
    }
    q.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(answer))
      ..close();
  }
}

void main() {
  // a real server, as set up in the CI, instead of the imitation
  final real = Platform.environment['MIEDZA_SERVER'];
  final email = Platform.environment['MIEDZA_EMAIL'] ?? 'a@example.com';
  final password =
      Platform.environment['MIEDZA_PASSWORD'] ?? 'long test password';
  final fake = FakeServer();
  late String url;
  late Directory dir;
  late Farm phone, computer;
  late Sync onPhone, onComputer;
  var run = 0;

  // a real server limits how often a password may be tried: log in once
  final session = <String, String>{};
  setUpAll(() async {
    url = real ?? await fake.start();
    if (real == null) return;
    final farm = Farm(Store.memory());
    await Sync(farm).login(url, email, password);
    for (final key in ['server', 'email', 'token', 'account']) {
      session[key] = farm.store.local(key);
    }
    farm.store.close();
  });
  tearDownAll(() => real == null ? fake.stop() : null);

  setUp(() async {
    run++;
    fake.records.clear();
    fake.changes.clear();
    fake.photos.clear();
    dir = Directory.systemTemp.createTempSync('miedza-sync');
    phone = Farm(Store.open('${dir.path}/a.db'));
    computer = Farm(Store.open('${dir.path}/b.db'));
    onPhone = Sync(phone);
    onComputer = Sync(computer);
    for (final sync in [onPhone, onComputer]) {
      if (real == null) {
        await sync.login(url, email, password);
      } else {
        session.forEach(sync.farm.store.setLocal);
      }
    }
  });

  tearDown(() {
    phone.store.close();
    computer.store.close();
    dir.deleteSync(recursive: true);
  });

  // ids differ between runs, as a real server keeps what earlier tests sent
  String id(String name) => '$name-$run-${dir.path.hashCode}';
  Map<String, Object?>? parcel(Farm farm, String rid) =>
      farm.store.all('parcel')[rid];
  void put(Farm farm, String rid, String number) =>
      farm.store.put('parcel', rid, {'number': number, 'area': 100});

  test('a photo travels with its picture and is removed', () async {
    phone.store.photoFolder = '${dir.path}/phone';
    computer.store.photoFolder = '${dir.path}/computer';
    final photo = FieldPhoto(id: id('f'), date: DateTime(2027, 5, 1));
    // a server checks the content: this is how a JPEG starts and ends
    final picture = [255, 216, 255, 224, 13, 10, 45, 45, 200, 255, 217];
    phone.addPhoto(photo, picture);
    expect((await onPhone.run())!.photosFailed, 0);
    expect((await onComputer.run())!.photosFailed, 0);
    expect(computer.photoFile(photo)!.readAsBytesSync(), picture);
    computer.deletePhoto(photo);
    await onComputer.run();
    await onPhone.run();
    expect(phone.photoFile(photo)!.existsSync(), isFalse);
    if (real == null) expect(fake.photos, isEmpty);
  });

  test('a scan and a recording travel with their records', () async {
    phone.store.photoFolder = '${dir.path}/phone';
    computer.store.photoFolder = '${dir.path}/computer';
    final paper = Paper(
      id: id('d'),
      kind: PaperKind.invoice,
      date: DateTime(2027, 5, 1),
      file: 'pdf',
      lines: const [],
    );
    final note = Note(id: id('n'), date: DateTime(2027, 5, 1), audio: 'm4a');
    // a server checks the content: how a PDF and an MP4 sound file start
    final pdf = '%PDF-1.4 %%EOF'.codeUnits;
    final sound = [
      0,
      0,
      0,
      24,
      ...'ftypmp42'.codeUnits,
      0,
      0,
      0,
      0,
      ...'mp42isom'.codeUnits,
    ];
    for (final (record, extension, bytes) in [
      (paper.id, paper.file, pdf),
      (note.id, note.audio, sound),
    ]) {
      final file = phone.attachment(record, extension)!;
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(bytes);
    }
    phone.savePaper(paper);
    phone.saveNote(note);
    expect((await onPhone.run())!.photosFailed, 0);
    expect((await onComputer.run())!.photosFailed, 0);
    expect(computer.attachment(paper.id, 'pdf')!.readAsBytesSync(), pdf);
    expect(computer.attachment(note.id, 'm4a')!.readAsBytesSync(), sound);
    computer.deletePaper(paper);
    computer.deleteNote(note);
    await onComputer.run();
    await onPhone.run();
    expect(phone.attachment(paper.id, 'pdf')!.existsSync(), isFalse);
    expect(phone.attachment(note.id, 'm4a')!.existsSync(), isFalse);
  });

  test('records travel both ways, removals too', () async {
    final a = id('a'), b = id('b');
    put(phone, a, '1');
    put(computer, b, '2');
    await onPhone.run();
    await onComputer.run();
    await onPhone.run();
    expect(parcel(phone, b)!['number'], '2');
    expect(parcel(computer, a)!['number'], '1');
    computer.store.delete('parcel', a);
    await onComputer.run();
    await onPhone.run();
    expect(parcel(phone, a), isNull);
    final quiet = await onPhone.run();
    expect((quiet!.sent, quiet.received), (0, 0));
  });

  test('changes of different fields are both kept', () async {
    final a = id('a');
    put(phone, a, '1');
    await onPhone.run();
    await onComputer.run();
    phone.store.put('parcel', a, {'number': 'phone', 'area': 100});
    computer.store.put('parcel', a, {'number': '1', 'area': 250});
    await onPhone.run();
    final result = await onComputer.run();
    await onPhone.run();
    expect(result!.conflicts, 0);
    for (final farm in [phone, computer]) {
      expect(parcel(farm, a), {'number': 'phone', 'area': 250});
    }
  });

  test(
    'one field changed twice: the later wins, asks, and can return',
    () async {
      final a = id('a');
      put(phone, a, '1');
      await onPhone.run();
      await onComputer.run();
      put(phone, a, 'phone');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      put(computer, a, 'computer');
      await onPhone.run();
      expect((await onComputer.run())!.conflicts, 1);
      expect((await onPhone.run())!.conflicts, 1);
      for (final farm in [phone, computer]) {
        expect(parcel(farm, a)!['number'], 'computer');
      }
      final found = phone.store.conflicts().singleWhere((c) => c.rid == a);
      expect(found.versions.map((v) => v.value), ['computer', 'phone']);
      phone.store.resolve(found, found.versions[1]);
      await onPhone.run();
      await onComputer.run();
      for (final farm in [phone, computer]) {
        expect(parcel(farm, a)!['number'], 'phone');
        expect(farm.store.conflicts().where((c) => c.rid == a), isEmpty);
      }
    },
  );

  test('an edit wins over a removal made elsewhere', () async {
    final a = id('a');
    put(phone, a, '1');
    await onPhone.run();
    await onComputer.run();
    computer.store.delete('parcel', a);
    put(phone, a, 'edited');
    await onComputer.run();
    await onPhone.run();
    await onComputer.run();
    for (final farm in [phone, computer]) {
      expect(parcel(farm, a)!['number'], 'edited');
    }
  });

  test('records of an older version come over once, on any device', () async {
    if (real != null) return; // there the old collection is read only
    fake.records.add({
      'id': 'old1',
      'kind': 'parcel',
      'rid': 'o',
      'data': {'number': '7', 'area': 3},
      'deleted': false,
      'updated': '2026-12-01 10:00:00.000Z',
    });
    fake.records.add({
      'id': 'old2',
      'kind': 'parcel',
      'rid': 'gone',
      'data': {'number': '8', 'area': 3},
      'deleted': true,
      'updated': '2026-12-01 10:00:00.000Z',
    });
    await onPhone.run();
    await onComputer.run();
    expect(parcel(phone, 'o')!['number'], '7');
    expect(parcel(computer, 'o')!['number'], '7');
    expect(fake.changes.where((c) => c['rid'] == 'o'), hasLength(1));
    expect(phone.store.conflicts(), isEmpty);
    expect(parcel(phone, 'gone'), isNull);
    expect(phone.store.record('parcel', 'gone')!.deleted, isTrue);
  });

  test('what an older version had stored is not lost', () async {
    // as written before changes existed
    final path = '${dir.path}/old.db';
    final old = Store.open(path);
    old.put('parcel', 'p', {'number': '1', 'area': 1});
    old.put('parcel', 'gone', {'number': '2', 'area': 1});
    old.delete('parcel', 'gone');
    old.close();
    final db = sqlite3.open(path)
      ..execute('DELETE FROM changes')
      ..execute("DELETE FROM local WHERE key = 'crdt'");
    db.close();
    final again = Store.open(path);
    expect(again.all('parcel')['p']!['number'], '1');
    expect(again.unsent().map((c) => c.rid), unorderedEquals(['p', 'gone']));
    // another device's change makes the removed record be joined again
    final written = again.unsent();
    final gone = written.firstWhere((c) => c.rid == 'gone');
    again.receive([gone], onServer: true);
    final copy = Store.memory();
    copy.receive(written, onServer: false);
    expect(copy.record('parcel', 'gone')!.deleted, isTrue);
    copy.close();
    again.close();
  });

  test('settings and the session stay on the device', () async {
    phone.setTheme('dark');
    await onPhone.run();
    await onComputer.run();
    expect(computer.store.all('setting'), isEmpty);
    final copy = File('${dir.path}/copy.db')
      ..writeAsBytesSync(phone.store.snapshot());
    final opened = Store.open(copy.path);
    expect(opened.local('token'), isEmpty);
    opened.close();
  });

  test('only the first account can be created from the app', () async {
    if (real != null) return; // the CI checks it while starting the server
    fake.accounts = 0;
    await onPhone.createAccount(url, email, password);
    expect(onPhone.loggedIn, isTrue);
    await expectLater(
      onComputer.createAccount(url, 'b@example.com', password),
      throwsA(isA<ServerException>()),
    );
  });

  test('the server tells about a change made elsewhere', () async {
    var told = 0;
    final live = LiveUpdates(url, () => onPhone.token, () => told++)..start();
    Future<void> until(int n) async {
      for (var i = 0; i < 100 && told < n; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }

    await until(1); // connected
    put(computer, id('live'), '7');
    await onComputer.run();
    await until(2);
    live.stop();
    expect(told, greaterThanOrEqualTo(2));
  });

  test('after an update, kinds skipped earlier are read again', () async {
    final w = id('work');
    computer.store.put('work', w, {
      'crop_id': 'none',
      'kind': 'other',
      'date': '2027-04-01',
      'done': true,
    });
    await onComputer.run();
    // as left by a version that did not know this kind
    phone.store.setLocal('cursor', '2999-01-01|z');
    phone.store.setLocal('kinds', 'parcel,crop,treatment');
    await onPhone.run();
    expect(phone.store.all('work')[w], isNotNull);
  });

  test('both devices are on the list of the account', () async {
    await onPhone.run();
    await onComputer.run();
    await onPhone.run();
    final list = await onPhone.devices();
    expect(list.where((d) => d.current), hasLength(1));
    expect(list.length, greaterThanOrEqualTo(2));
  });

  test('a worker adds work, other changes are taken back', () async {
    if (real == null) return; // the rules live on the server
    phone.store.put('parcel', 'r1', {'number': '1', 'area': 100});
    await onPhone.run();
    const hired = 'password of a worker';
    await onPhone.addAccount('worker@example.com', hired, 'worker');
    await onPhone.addAccount('viewer@example.com', hired, 'viewer');
    final accounts = await onPhone.accounts();
    expect(
      accounts.map((a) => a.email),
      containsAll(['worker@example.com', 'viewer@example.com']),
    );

    final workerFarm = Farm(Store.memory());
    final worker = Sync(workerFarm);
    await worker.login(url, 'worker@example.com', hired);
    await worker.run();
    expect(worker.role, 'worker');
    expect(parcel(workerFarm, 'r1'), isNotNull);
    workerFarm.store.put('work', 'w1', {'name': 'plough'});
    workerFarm.store.put('parcel', 'r1', {'number': '9', 'area': 100});
    workerFarm.store.put('parcel', 'r2', {'number': '2', 'area': 100});
    final result = (await worker.run())!;
    expect(result.refused, 2);
    expect(parcel(workerFarm, 'r1')!['number'], '1');
    expect(parcel(workerFarm, 'r2'), isNull);
    // no removing, no accounts, no role of one's own
    workerFarm.store.delete('work', 'w1');
    expect((await worker.run())!.refused, 1);
    await expectLater(
      worker.addAccount('x@example.com', hired, 'owner'),
      throwsA(anything),
    );
    final own = accounts.firstWhere((a) => a.email == 'worker@example.com');
    await expectLater(worker.setRole(own.id, 'owner'), throwsA(anything));

    final viewerFarm = Farm(Store.memory());
    final viewer = Sync(viewerFarm);
    await viewer.login(url, 'viewer@example.com', hired);
    viewerFarm.store.put('work', 'w2', {'name': 'sow'});
    expect((await viewer.run())!.refused, 1);
    expect(viewerFarm.store.record('work', 'w1'), isNotNull);

    await onPhone.run();
    expect(phone.store.record('work', 'w1')!.deleted, isFalse);
    expect(phone.store.record('work', 'w2'), isNull);

    // a role made by the owner: only notes, and removing them
    final notes = levelKinds('media', Level.delete);
    await onPhone.saveRole('Oborowy', notes);
    expect((await onPhone.grants())['Oborowy'], notes);
    expect(levelOf('media', notes), Level.delete);
    await onPhone.setRole(own.id, 'Oborowy');
    workerFarm.store.put('note', 'n1', {'name': 'note'});
    workerFarm.store.put('work', 'w3', {'name': 'harrow'});
    var changed = (await worker.run())!;
    expect((changed.sent, changed.refused), (1, 1));
    workerFarm.store.delete('note', 'n1');
    expect((await worker.run())!.refused, 0);
    await onPhone.saveRole('Oborowy', levelKinds('field', Level.edit));
    workerFarm.store.put('note', 'n2', {'name': 'note'});
    workerFarm.store.put('work', 'w4', {'name': 'roll'});
    changed = (await worker.run())!;
    expect((changed.sent, changed.refused), (1, 1));
    await expectLater(worker.saveRole('Boss', {'parcel'}), throwsA(anything));
    await expectLater(
      onPhone.saveRole('viewer', {'parcel'}),
      throwsA(isA<FormatException>()),
    );

    // a blocked account loses access at once
    await onPhone.setRole(own.id, 'blocked');
    await expectLater(worker.run(), throwsA(anything));
    workerFarm.store.close();
    viewerFarm.store.close();
  });

  test('invoices reach only accounts allowed to see money', () async {
    if (real == null) return; // the rules live on the server
    phone.store.photoFolder = '${dir.path}/phone';
    final paper = Paper(
      id: id('m'),
      kind: PaperKind.invoice,
      date: DateTime(2027, 5, 1),
      file: 'pdf',
      lines: const [],
    );
    final file = phone.attachment(paper.id, 'pdf')!;
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync('%PDF-1.4 %%EOF'.codeUnits);
    phone.savePaper(paper);
    phone.store.put('parcel', 'p$run', {'number': '1', 'area': 100});
    await onPhone.run();
    const hired = 'password of a worker';
    final email = 'money$run@example.com';
    await onPhone.addAccount(email, hired, 'worker');

    final other = Farm(Store.memory());
    other.store.photoFolder = '${dir.path}/worker';
    final worker = Sync(other);
    await worker.login(url, email, hired);
    await worker.run();
    expect(other.seesMoney, isFalse);
    expect(other.can('work'), isTrue);
    expect(other.can('parcel'), isFalse);
    expect(other.mayRemove('work'), isFalse);
    expect(other.papers, isEmpty);
    expect(other.attachment(paper.id, 'pdf')!.existsSync(), isFalse);

    final own = (await onPhone.accounts()).firstWhere((a) => a.email == email);
    await onPhone.saveRole('Ksiegowa$run', {
      ...levelKinds('papers', Level.view),
      ...levelKinds('field', Level.view),
    });
    await onPhone.setRole(own.id, 'Ksiegowa$run');
    await worker.run();
    await worker.run();
    expect(other.seesMoney, isTrue);
    expect(other.papers.map((p) => p.id), contains(paper.id));
    expect(other.attachment(paper.id, 'pdf')!.existsSync(), isTrue);

    expect(other.can('work'), isFalse);
    expect(other.sees('parcel'), isFalse);
    expect(other.parcels, isEmpty);

    // taken away again: gone from the device
    await onPhone.setRole(own.id, 'worker');
    await worker.run();
    expect(other.papers, isEmpty);
    expect(other.attachment(paper.id, 'pdf')!.existsSync(), isFalse);
    other.store.close();
  });

  test('a new password needs 8 characters and ends the old one', () async {
    await expectLater(
      onPhone.changePassword(password, 'short'),
      throwsA(isA<FormatException>()),
    );
    if (real == null) return;
    const next = 'another long password';
    await expectLater(
      onPhone.changePassword('not the old password', next),
      throwsA(anything),
    );
    await onPhone.changePassword(password, next);
    // the session of the other device is over
    await expectLater(onComputer.run(), throwsA(anything));
    expect(onComputer.loggedIn, isFalse);
    await onPhone.changePassword(next, password);
  });

  test('a scanned code lets a device in once the other agrees', () async {
    if (real == null) return; // the handshake lives on the server
    final farm = Farm(Store.memory());
    addTearDown(farm.store.close);
    final fresh = Sync(farm);
    const every = Duration(milliseconds: 100);
    // an earlier test changed the password, which ended the saved session
    await onPhone.login(url, email, password);

    final secret = await onPhone.openPairing();
    expect(await onPhone.pairingAsked(secret), isNull);
    final joined = fresh.joinByCode(url, email, secret, every: every);
    String? name;
    while ((name = await onPhone.pairingAsked(secret)) == null) {
      await Future<void>.delayed(every);
    }
    expect(name, contains(' · '));
    expect(fresh.loggedIn, isFalse);
    // a second one with the same code is not let in
    await expectLater(
      Sync(farm).joinByCode(url, email, secret, every: every),
      throwsA(isA<ServerException>()),
    );
    await onPhone.answerPairing(secret, yes: true);
    expect(await joined, isTrue);
    expect(fresh.loggedIn, isTrue);
    await fresh.run();
    // used up
    await expectLater(
      onPhone.pairingAsked(secret),
      throwsA(isA<ServerException>()),
    );

    // refused
    final other = await onPhone.openPairing();
    final farm2 = Farm(Store.memory());
    addTearDown(farm2.store.close);
    final refused = expectLater(
      Sync(farm2).joinByCode(url, email, other, every: every),
      throwsA(isA<ServerException>()),
    );
    while (await onPhone.pairingAsked(other) == null) {
      await Future<void>.delayed(every);
    }
    await onPhone.answerPairing(other, yes: false);
    await refused;
  });

  test('plain http only at home', () {
    expect(normalizeServer('192.168.1.101:8095'), 'http://192.168.1.101:8095');
    expect(normalizeServer('https://example.com/x'), 'https://example.com');
    expect(() => normalizeServer('example.com'), throwsFormatException);
  });

  // empties the server, so it stays last
  test('a wipe needs the password and empties the other device', () async {
    // an earlier test changed the password, which ended the saved session
    for (final sync in [onPhone, onComputer]) {
      await sync.login(url, email, password);
    }
    put(phone, id('p'), '1');
    await onPhone.run();
    await onComputer.run();
    expect(parcel(computer, id('p')), isNotNull);
    Future<void> ask(String word) => callServer(
      url,
      'POST',
      '/api/miedza/wipe',
      token: onPhone.token,
      body: {'password': word},
    );
    await expectLater(
      ask('wrong password here'),
      throwsA(isA<ServerException>()),
    );
    await ask(password);
    await onComputer.run();
    expect(parcel(computer, id('p')), isNull);
    await onPhone.run();
    expect(parcel(phone, id('p')), isNull);
  }, skip: Platform.environment['MIEDZA_WIPE'] == null);
}
