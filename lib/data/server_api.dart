import 'dart:async';
import 'dart:convert';
import 'dart:io';

class ServerException implements Exception {
  ServerException(this.status);
  final int status;
  @override
  String toString() => 'HTTP $status';
}

/// The address as typed, with plain http allowed only at home and over a VPN.
/// Throws FormatException with a translation key.
String normalizeServer(String input) {
  var s = input.trim();
  if (!s.contains('://')) s = 'http://$s';
  final u = Uri.tryParse(s);
  if (u == null || u.host.isEmpty || !['http', 'https'].contains(u.scheme)) {
    throw const FormatException('sync.error.address');
  }
  if (u.scheme == 'http' && !isLocalHost(u.host)) {
    throw const FormatException('sync.error.https');
  }
  return u.origin;
}

bool isLocalHost(String host) {
  if (host == 'localhost' ||
      host.endsWith('.local') ||
      host.endsWith('.lan') ||
      host.endsWith('.home.arpa') ||
      // names of Tailscale, which encrypts the way itself
      host.endsWith('.ts.net')) {
    return true;
  }
  final ip = InternetAddress.tryParse(host);
  if (ip == null || ip.type != InternetAddressType.IPv4) return false;
  final b = ip.rawAddress;
  return b[0] == 10 ||
      b[0] == 127 ||
      (b[0] == 100 && b[1] >= 64 && b[1] < 128) ||
      (b[0] == 172 && b[1] >= 16 && b[1] < 32) ||
      (b[0] == 192 && b[1] == 168);
}

/// One JSON request to the PocketBase server.
Future<Map<String, Object?>> callServer(
  String server,
  String method,
  String path, {
  String? token,
  Map<String, String>? query,
  Object? body,
}) async {
  final uri = Uri.parse('$server$path').replace(queryParameters: query);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    return await () async {
      final request = await client.openUrl(method, uri);
      // the token must not reach another address
      request.followRedirects = false;
      if (token != null) request.headers.set('authorization', token);
      if (body != null) {
        final bytes = utf8.encode(jsonEncode(body));
        request.headers.contentType = ContentType.json;
        request.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close();
      final text = await utf8.decodeStream(response);
      if (response.statusCode < 200 || response.statusCode > 299) {
        throw ServerException(response.statusCode);
      }
      // 204 comes without a body
      final answer = text.isEmpty ? <String, Object?>{} : jsonDecode(text);
      // a batch answers with a list
      return answer is Map
          ? answer.cast<String, Object?>()
          : <String, Object?>{'items': answer};
    }().timeout(const Duration(seconds: 30));
  } finally {
    client.close(force: true);
  }
}

Future<T> _with<T>(Future<T> Function(HttpClient) run) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    return await run(client).timeout(const Duration(minutes: 2));
  } finally {
    client.close(force: true);
  }
}

/// Creates a record with one file, as a multipart form.
Future<void> uploadFile(
  String server,
  String path,
  String token,
  Map<String, String> fields,
  String fileName,
  List<int> bytes,
) => _with((client) async {
  final boundary = 'miedza-${DateTime.now().microsecondsSinceEpoch}';
  final body = <int>[
    for (final e in fields.entries)
      ...utf8.encode(
        '--$boundary\r\ncontent-disposition: form-data; '
        'name="${e.key}"\r\n\r\n${e.value}\r\n',
      ),
    ...utf8.encode(
      '--$boundary\r\ncontent-disposition: form-data; name="file"; '
      'filename="$fileName"\r\ncontent-type: application/octet-stream'
      '\r\n\r\n',
    ),
    ...bytes,
    ...utf8.encode('\r\n--$boundary--\r\n'),
  ];
  final request = await client.postUrl(Uri.parse('$server$path'));
  request.followRedirects = false;
  request.headers
    ..set('authorization', token)
    ..set('content-type', 'multipart/form-data; boundary=$boundary');
  request.contentLength = body.length;
  request.add(body);
  final response = await request.close();
  await response.drain<void>();
  if (response.statusCode < 200 || response.statusCode > 299) {
    throw ServerException(response.statusCode);
  }
});

Future<List<int>> downloadFile(String server, String path, String fileToken) =>
    _with((client) async {
      final uri = Uri.parse('$server$path')
          .replace(queryParameters: {'token': fileToken});
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      final response = await request.close();
      if (response.statusCode != 200) {
        await response.drain<void>();
        throw ServerException(response.statusCode);
      }
      return [await for (final chunk in response) ...chunk];
    });
