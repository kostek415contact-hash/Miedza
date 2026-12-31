import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/sync/updater.dart';

void main() {
  Future<String> get(List<int> body, {String? encoding}) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      if (encoding != null) {
        request.response.headers.set('content-encoding', encoding);
      }
      request.response
        ..add(body)
        ..close();
    });
    try {
      return utf8.decode(
        await download(Uri.parse('http://127.0.0.1:${server.port}/')),
      );
    } finally {
      await server.close(force: true);
    }
  }

  const answer = '0\nSRID=4326;POLYGON((17.19 52.90))';

  test('a plain answer marked as gzip is read as it is', () async {
    expect(await get(utf8.encode(answer), encoding: 'gzip'), answer);
  });

  test('a real gzip answer is unpacked', () async {
    expect(
      await get(gzip.encode(utf8.encode(answer)), encoding: 'gzip'),
      answer,
    );
  });
}
