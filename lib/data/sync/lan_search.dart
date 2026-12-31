import 'dart:convert';
import 'dart:io';

/// Addresses in the /24 networks of this device's private addresses.
List<String> neighbours(Iterable<String> own) => {
  for (final ip in own)
    if (ip.startsWith('192.168.') ||
        ip.startsWith('10.') ||
        RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(ip))
      for (var i = 1; i < 255; i++)
        '${ip.substring(0, ip.lastIndexOf('.'))}.$i',
}.toList();

/// Whether a server answers at [url] the way PocketBase does.
Future<bool> answers(HttpClient client, String url) async {
  try {
    final request = await client.getUrl(Uri.parse('$url/api/health'));
    final response = await request.close().timeout(const Duration(seconds: 2));
    final text = await utf8.decodeStream(response);
    return response.statusCode == 200 &&
        (jsonDecode(text) as Map)['code'] == 200;
  } catch (_) {
    return false;
  }
}

/// Servers in the home network on [port].
Future<List<String>> findServers({int port = 8095}) async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  final hosts = neighbours([
    for (final i in interfaces)
      for (final a in i.addresses) a.address,
  ]);
  final client = HttpClient()
    ..connectionTimeout = const Duration(milliseconds: 700);
  final found = <String>[];
  var next = 0;
  Future<void> worker() async {
    while (next < hosts.length) {
      final url = 'http://${hosts[next++]}:$port';
      if (await answers(client, url)) found.add(url);
    }
  }

  await Future.wait([for (var i = 0; i < 48; i++) worker()]);
  client.close(force: true);
  return found..sort();
}
