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
      host.endsWith('.home.arpa')) {
    return true;
  }
  final ip = InternetAddress.tryParse(host);
  if (ip == null || ip.type != InternetAddressType.IPv4) return false;
  final b = ip.rawAddress;
  return b[0] == 10 ||
      b[0] == 127 ||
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
      return text.isEmpty
          ? <String, Object?>{}
          : (jsonDecode(text) as Map).cast<String, Object?>();
    }().timeout(const Duration(seconds: 30));
  } finally {
    client.close(force: true);
  }
}
