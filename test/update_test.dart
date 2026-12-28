import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/updater.dart';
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

  test('every update text key has a translation', () {
    final used = RegExp(r"'(update\.[a-z_.]+)'");
    for (final file in ['lib/data/updater.dart', 'lib/ui/update_dialog.dart']) {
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
