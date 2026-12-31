import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

class ProxmoxException implements Exception {
  ProxmoxException(this.key, [this.detail = '']);
  final String key, detail;
}

/// The certificate is not the one accepted before; [fingerprint] is the one the
/// host shows now.
class UnknownCertificate implements Exception {
  UnknownCertificate(this.fingerprint);
  final String fingerprint;
}

String fingerprintOf(List<int> der) => sha256
    .convert(der)
    .bytes
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join(':')
    .toUpperCase();

typedef PveContainer = ({String node, int id, String name, String status});

/// The few calls of the Proxmox API which manage the container of the server.
/// Only https; a self signed certificate is accepted by its fingerprint.
class Proxmox {
  Proxmox({
    required this.host,
    required this.token,
    this.fingerprint = '',
    Uri? base,
  }) : base = base ?? Uri.parse('https://$host:8006');

  final String host;

  /// "user@realm!name=secret".
  final String token;
  final String fingerprint;
  final Uri base;

  Future<Object?> _call(
    String method,
    String path, [
    Map<String, String>? form,
  ]) async {
    String? seen;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..badCertificateCallback = (cert, _, _) {
        seen = fingerprintOf(cert.der);
        return seen == fingerprint;
      };
    try {
      final request = await client.openUrl(
        method,
        base.resolve('/api2/json$path'),
      );
      request.headers.set('Authorization', 'PVEAPIToken=$token');
      if (form != null) {
        request.headers.contentType = ContentType(
          'application',
          'x-www-form-urlencoded',
        );
        request.write(Uri(queryParameters: form).query);
      }
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      final text = await utf8.decodeStream(response);
      if (response.statusCode == 401) throw ProxmoxException('pve.error.token');
      if (response.statusCode == 403) {
        throw ProxmoxException('pve.error.rights');
      }
      if (response.statusCode != 200) {
        throw ProxmoxException(
          'pve.error.other',
          '${response.statusCode} ${response.reasonPhrase}',
        );
      }
      return (jsonDecode(text) as Map)['data'];
    } on HandshakeException {
      if (seen != null) throw UnknownCertificate(seen!);
      throw ProxmoxException('pve.error.connection');
    } on IOException {
      throw ProxmoxException('pve.error.connection');
    } on TimeoutException {
      throw ProxmoxException('pve.error.connection');
    } finally {
      client.close(force: true);
    }
  }

  Future<List<PveContainer>> containers() async => [
    for (final x in await _call('GET', '/cluster/resources?type=vm') as List)
      if ((x as Map)['type'] == 'lxc')
        (
          node: '${x['node']}',
          id: (x['vmid'] as num).toInt(),
          name: '${x['name']}',
          status: '${x['status']}',
        ),
  ];

  String _at(PveContainer c) => '/nodes/${c.node}/lxc/${c.id}';

  Future<Map<String, Object?>> status(PveContainer c) async =>
      (await _call('GET', '${_at(c)}/status/current') as Map)
          .cast<String, Object?>();

  /// [action]: start, reboot or shutdown.
  Future<void> power(PveContainer c, String action) =>
      _call('POST', '${_at(c)}/status/$action', {});

  Future<List<({String name, int time})>> snapshots(PveContainer c) async => [
    for (final x in await _call('GET', '${_at(c)}/snapshot') as List)
      if ((x as Map)['name'] != 'current')
        (name: '${x['name']}', time: (x['snaptime'] as num?)?.toInt() ?? 0),
  ]..sort((a, b) => b.time.compareTo(a.time));

  Future<void> snapshot(PveContainer c, String name) =>
      _call('POST', '${_at(c)}/snapshot', {'snapname': name});

  Future<void> rollback(PveContainer c, String name) => _call(
    'POST',
    '${_at(c)}/snapshot/${Uri.encodeComponent(name)}/rollback',
    {},
  );

  Future<void> resize(
    PveContainer c, {
    required int cores,
    required int memory,
  }) => _call('PUT', '${_at(c)}/config', {
    'cores': '$cores',
    'memory': '$memory',
  });
}
