import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart'
    show AssetBundle, AssetManifest, rootBundle;
import 'package:path/path.dart' as p;

import 'lan_search.dart';

/// The same as VER of tools/serwer.sh.
const pocketBaseVersion = '0.43.3';

const _download =
    'https://github.com/pocketbase/pocketbase/releases/download/'
    'v$pocketBaseVersion';

/// Checksum of [name] in the list published with a release.
String? checksumOf(String list, String name) => RegExp(
  '^([0-9a-f]{64})\\s+\\*?${RegExp.escape(name)}\$',
  multiLine: true,
).firstMatch(list)?[1];

/// The unit of the user's systemd which keeps the server running.
String serverUnit(String dir) {
  String q(String s) =>
      '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll('%', '%%')}"';
  return '''
[Unit]
Description=Serwer Miedzy (PocketBase)

[Service]
ExecStart=${q(p.join(dir, 'pocketbase'))} serve --http=0.0.0.0:8095 ${q('--dir=${p.join(dir, 'pb_data')}')} ${q('--migrationsDir=${p.join(dir, 'pb_migrations')}')} ${q('--hooksDir=${p.join(dir, 'pb_hooks')}')}
Restart=always
RestartSec=5

[Install]
WantedBy=default.target
''';
}

/// A server on this computer, installed and run by the app (Linux, systemd).
class LocalServer {
  LocalServer(this.home);

  final String home;

  static const url = 'http://127.0.0.1:8095';

  String get dir => p.join(home, '.local', 'share', 'miedza-server');
  File get _unit =>
      File(p.join(home, '.config', 'systemd', 'user', 'miedza-local.service'));

  bool get installed => _unit.existsSync();

  Future<List<int>> _get(HttpClient client, String url) async {
    final response = await (await client.getUrl(Uri.parse(url))).close();
    if (response.statusCode != 200) {
      throw HttpException('${response.statusCode}', uri: Uri.parse(url));
    }
    return [for (final part in await response.toList()) ...part];
  }

  /// Downloads the server, checks it and copies the collections and rules.
  Future<void> _files(AssetBundle assets) async {
    final binary = File(p.join(dir, 'pocketbase'));
    if (!binary.existsSync()) {
      final arch = (await Process.run('uname', [
        '-m',
      ])).stdout.toString().trim();
      final cpu = switch (arch) {
        'x86_64' => 'amd64',
        'aarch64' => 'arm64',
        _ => throw UnsupportedError(arch),
      };
      final name = 'pocketbase_${pocketBaseVersion}_linux_$cpu.zip';
      final client = HttpClient();
      try {
        final zip = await _get(client, '$_download/$name');
        final sums = String.fromCharCodes(
          await _get(client, '$_download/checksums.txt'),
        );
        if (checksumOf(sums, name) != sha256.convert(zip).toString()) {
          throw const FormatException('checksum');
        }
        final found = ZipDecoder().decodeBytes(zip).findFile('pocketbase')!;
        Directory(dir).createSync(recursive: true);
        binary.writeAsBytesSync(found.content as List<int>);
        await Process.run('chmod', ['755', binary.path]);
      } finally {
        client.close();
      }
    }
    final manifest = await AssetManifest.loadFromAssetBundle(assets);
    for (final asset in manifest.listAssets()) {
      if (!asset.startsWith('server/')) continue;
      final file = File(p.join(dir, p.relative(asset, from: 'server')));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(await assets.loadString(asset));
    }
  }

  Future<void> _systemctl(List<String> args) async {
    final r = await Process.run('systemctl', ['--user', ...args]);
    if (r.exitCode != 0) {
      throw ProcessException('systemctl', args, '${r.stderr}');
    }
  }

  Future<void> install({AssetBundle? assets}) async {
    await _files(assets ?? rootBundle);
    _unit.parent.createSync(recursive: true);
    _unit.writeAsStringSync(serverUnit(dir));
    await _systemctl(['daemon-reload']);
    await _systemctl(['enable', 'miedza-local']);
    await _systemctl(['restart', 'miedza-local']);
    final client = HttpClient();
    try {
      for (var i = 0; i < 15; i++) {
        if (await answers(client, url)) return;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      throw const FormatException('start');
    } finally {
      client.close(force: true);
    }
  }

  /// Stops the server; its data stays.
  Future<void> remove() async {
    await _systemctl(['disable', '--now', 'miedza-local']);
    _unit.deleteSync();
    await _systemctl(['daemon-reload']);
  }

  /// The address for the other devices at home.
  static Future<String?> address() async {
    final all = await NetworkInterface.list(type: InternetAddressType.IPv4);
    for (final i in all) {
      for (final a in i.addresses) {
        if (a.address.startsWith('192.168.') || a.address.startsWith('10.')) {
          return 'http://${a.address}:8095';
        }
      }
    }
    return null;
  }
}
