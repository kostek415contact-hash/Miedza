import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/sync/updater.dart';
import 'package:miedza/l10n/pl.dart';

void main() {
  test('picks the file for this system from SHA256SUMS', () {
    const sums =
        'aa  miedza-0.1.10-TESTOWY.apk\n'
        'bb  miedza-0.1.10-linux.tar.gz\n'
        'cc  miedza-0.1.10-windows-setup.exe\n';
    final u = pickUpdate(sums, 'linux', '0.1.9')!;
    expect(u.version, '0.1.10');
    expect(u.sha256sum, 'bb');
    expect(
      u.url,
      'https://github.com/kostek415contact-hash/Miedza/releases/download/'
      'v0.1.10/miedza-0.1.10-linux.tar.gz',
    );
    expect(pickUpdate(sums, 'windows', '0.1.9')!.sha256sum, 'cc');
    expect(pickUpdate(sums, 'android', '0.1.9'), isNull);
    expect(pickUpdate(sums, 'linux', '0.1.10'), isNull);
    expect(downloadProgress(1048576, 2097152).done, 0.5);
    expect(downloadProgress(1048576, -1).done, isNull);
  });

  test('the parts report megabytes, with the total when known', () {
    final p = partsProgress(1048576, 4194304, 1, 2);
    expect((p.args['got'], p.args['total'], p.done), ('1,0', '4,0', 0.25));
    final unknown = partsProgress(1048576, 0, 2, 4);
    expect(unknown.args.containsKey('total'), isFalse);
    expect(unknown.done, 0.25);
  });

  test('only the changed files are fetched', () async {
    final root = Directory.systemTemp.createTempSync('miedza-parts');
    addTearDown(() => root.deleteSync(recursive: true));
    final old = Directory('${root.path}/old')..createSync();
    final target = Directory('${root.path}/new');
    File('${old.path}/same').writeAsStringSync('same');
    File('${old.path}/changed').writeAsStringSync('old');
    String hash(String s) => sha256.convert(utf8.encode(s)).toString();
    final list = parseFileList(
      '${hash('same')} - same\n${hash('new')} x changed\n'
      '${hash('added')} - lib/added\n',
    );
    final fetched = <String>[];
    await assembleFiles(list, old, target, (h, _) async {
      fetched.add(h);
      return gzip.encode(utf8.encode(h == hash('new') ? 'new' : 'added'));
    });
    expect(fetched, [hash('new'), hash('added')]);
    expect(File('${target.path}/same').readAsStringSync(), 'same');
    expect(File('${target.path}/changed').readAsStringSync(), 'new');
    expect(File('${target.path}/lib/added').readAsStringSync(), 'added');
    await expectLater(
      assembleFiles(list, old, target, (_, _) async => gzip.encode([1])),
      throwsFormatException,
    );
    expect(() => parseFileList('${hash('x')} - ../x'), throwsFormatException);
    final sums =
        '${'a' * 64}  miedza-1.0.0-linux.tar.gz\n'
        '${'b' * 64}  miedza-1.0.0-linux.files\n';
    expect(pickUpdate(sums, 'linux', '0.1.0')!.filesSha256, 'b' * 64);
  });

  test('changes of all versions the user has missed', () {
    const log =
        '# Zmiany\n\n## 0.10.0\n\n- trzecia\n\n## 0.9.1\n\n- druga\n\n'
        '## 0.9.0\n\n- pierwsza\n';
    expect(
      changesSince(log, '0.9.0', '0.10.0'),
      '0.10.0\n• trzecia\n\n0.9.1\n• druga',
    );
    expect(changesSince(log, '0.9.1', '0.9.1'), '');
  });

  test('every update text key has a translation', () {
    final used = RegExp(r"'(update\.[a-z_.]+)'");
    for (final file in [
      'lib/data/sync/updater.dart',
      'lib/ui/settings/update_dialog.dart',
    ]) {
      for (final m in used.allMatches(File(file).readAsStringSync())) {
        expect(polish, contains(m[1]));
      }
    }
  });

  test('an interrupted download is resumed', () async {
    final file = List.generate(100000, (i) => i % 251);
    final ranges = <String?>[];
    final server = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(server.close);
    server.listen((socket) {
      socket.listen((bytes) async {
        final range = RegExp(
          r'range: bytes=(\d+)-',
          caseSensitive: false,
        ).firstMatch(String.fromCharCodes(bytes))?[1];
        ranges.add(range);
        final from = int.parse(range ?? '0');
        final rest = file.sublist(from);
        final head = range == null
            ? 'HTTP/1.1 200 OK\r\n'
            : 'HTTP/1.1 206 Partial Content\r\n'
                  'Content-Range: bytes $from-${file.length - 1}/${file.length}\r\n';
        socket.write(
          '${head}Content-Length: ${rest.length}\r\nConnection: close\r\n\r\n',
        );
        // the first two attempts stop halfway
        socket.add(ranges.length < 3 ? rest.sublist(0, 30000) : rest);
        await socket.flush();
        await socket.close();
      });
    });
    final got = await download(
      Uri.parse('http://127.0.0.1:${server.port}/x'),
      null,
      Duration.zero,
    );
    expect(got, file);
    expect(ranges, [null, '30000', '60000']);
  });
}
