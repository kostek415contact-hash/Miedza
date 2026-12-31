import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/sync/proxmox.dart';

void main() {
  test('containers, power and snapshots over the Proxmox API', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final seen = <String>[];
    server.listen((q) async {
      final body = await utf8.decodeStream(q);
      seen.add('${q.method} ${q.uri.path} $body');
      expect(q.headers.value('Authorization'), 'PVEAPIToken=a@pam!t=s');
      final data = q.uri.path.endsWith('/resources')
          ? [
              {
                'type': 'lxc',
                'node': 'pve',
                'vmid': 105,
                'name': 'miedza',
                'status': 'running',
              },
              {'type': 'qemu', 'node': 'pve', 'vmid': 100},
            ]
          : q.uri.path.endsWith('/snapshot') && q.method == 'GET'
          ? [
              {'name': 'old', 'snaptime': 1},
              {'name': 'current'},
              {'name': 'new', 'snaptime': 2},
            ]
          : null;
      q.response
        ..write(jsonEncode({'data': data}))
        ..close();
    });
    final api = Proxmox(
      host: 'x',
      token: 'a@pam!t=s',
      base: Uri.parse('http://127.0.0.1:${server.port}'),
    );
    final found = await api.containers();
    expect(found.single.id, 105);
    expect((await api.snapshots(found.single)).map((s) => s.name), [
      'new',
      'old',
    ]);
    await api.power(found.single, 'reboot');
    await api.snapshot(found.single, 'miedza-1');
    expect(seen, contains('POST /api2/json/nodes/pve/lxc/105/status/reboot '));
    expect(
      seen,
      contains('POST /api2/json/nodes/pve/lxc/105/snapshot snapname=miedza-1'),
    );
    await server.close(force: true);
  });
}
