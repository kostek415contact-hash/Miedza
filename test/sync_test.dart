import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/business.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/live_updates.dart';
import 'package:miedza/data/server_api.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/data/sync.dart';
import 'package:miedza/domain/photo.dart';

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

  String _stamp() => '${++_clock}'.padLeft(8, '0');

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
    Object answer = {};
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
    } else if (q.method == 'GET') {
      final filter = q.uri.queryParameters['filter'] ?? '';
      final values = [
        for (final m in RegExp('"([^"]*)"').allMatches(filter)) m[1]!,
      ];
      final items =
          records.where((r) {
              if (filter.startsWith('kind=')) {
                return r['kind'] == values[0] && r['rid'] == values[1];
              }
              if (values.isEmpty) return true;
              final updated = r['updated'] as String;
              return updated.compareTo(values[0]) > 0 ||
                  (updated == values[1] &&
                      (r['id'] as String).compareTo(values[2]) > 0);
            }).toList()
            ..sort((a, b) => '${a['updated']}'.compareTo('${b['updated']}'));
      answer = {'items': items.take(200).toList()};
    } else if (q.method == 'POST') {
      final taken = records.any(
        (r) => r['kind'] == body['kind'] && r['rid'] == body['rid'],
      );
      if (taken || body['rev'] != 1) {
        status = 400;
      } else {
        records.add(
          answer = {...body, 'id': 'r${records.length}', 'updated': _stamp()},
        );
      }
    } else {
      final r = records.firstWhere((r) => r['id'] == q.uri.pathSegments.last);
      if ((body['rev'] as int) <= (r['rev'] as int)) {
        status = 404;
      } else {
        r.addAll({...body, 'updated': _stamp()});
        answer = r;
      }
    }
    if (q.uri.path.contains('/collections/records/') &&
        q.method != 'GET' &&
        status == 200) {
      for (final l in listeners) {
        l.write('event:records/*\ndata:{}\n\n');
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
  final password = Platform.environment['MIEDZA_PASSWORD'] ?? 'password123';
  final fake = FakeServer();
  late String url;
  late Directory dir;
  late Farm phone, computer;
  late Sync onPhone, onComputer;
  var run = 0;

  setUpAll(() async => url = real ?? await fake.start());
  tearDownAll(() => real == null ? fake.stop() : null);

  setUp(() async {
    run++;
    fake.records.clear();
    fake.photos.clear();
    dir = Directory.systemTemp.createTempSync('miedza-sync');
    phone = Farm(Store.open('${dir.path}/a.db'));
    computer = Farm(Store.open('${dir.path}/b.db'));
    onPhone = Sync(phone);
    onComputer = Sync(computer);
    await onPhone.login(url, email, password);
    await onComputer.login(url, email, password);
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

  test('a change on both devices keeps the server one and a copy', () async {
    final a = id('a');
    put(phone, a, '1');
    await onPhone.run();
    await onComputer.run();
    put(phone, a, 'phone');
    put(computer, a, 'computer');
    await onPhone.run();
    final result = await onComputer.run();
    expect(result!.conflicts, 1);
    expect(parcel(computer, a)!['number'], 'phone');
    expect(File('${dir.path}/before-conflict.db').existsSync(), isTrue);
  });

  test('an edit wins over a removal made elsewhere', () async {
    final a = id('a');
    put(phone, a, '1');
    await onPhone.run();
    await onComputer.run();
    computer.store.delete('parcel', a);
    await onComputer.run();
    put(phone, a, 'edited');
    await onPhone.run();
    await onComputer.run();
    expect(parcel(computer, a)!['number'], 'edited');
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

  test('plain http only at home', () {
    expect(normalizeServer('192.168.1.101:8095'), 'http://192.168.1.101:8095');
    expect(normalizeServer('https://example.com/x'), 'https://example.com');
    expect(() => normalizeServer('example.com'), throwsFormatException);
  });
}
