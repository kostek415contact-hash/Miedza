import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../version.dart';

class Update {
  Update(this.version, this.fileName, this.url, this.sha256sum);
  final String version, fileName, url, sha256sum;
}

/// Plain download addresses, not the API: without a login GitHub's API limits
/// requests per IP address.
const _releases = 'https://github.com/$repository/releases';

int compareVersions(String a, String b) {
  final x = a.split('.').map(int.parse).toList();
  final y = b.split('.').map(int.parse).toList();
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d.sign;
  }
  return 0;
}

/// On Android the TESTOWY files are skipped: they cannot update the app.
RegExp assetPattern(String os) => switch (os) {
  'android' => RegExp(r'^miedza-\d+\.\d+\.\d+\.apk$'),
  'windows' => RegExp(r'^miedza-\d+\.\d+\.\d+-windows-setup\.exe$'),
  _ => RegExp(r'^miedza-\d+\.\d+\.\d+-linux\.tar\.gz$'),
};

/// The update for this system, if SHA256SUMS of the latest release lists a file
/// newer than [current].
Update? pickUpdate(String sums, String os, String current) {
  for (final line in sums.split('\n')) {
    final f = line.trim().split(RegExp(r'\s+'));
    if (f.length != 2) continue;
    final name = f[1].replaceFirst('*', '');
    if (!assetPattern(os).hasMatch(name)) continue;
    final version = RegExp(r'\d+\.\d+\.\d+').firstMatch(name)!.group(0)!;
    if (compareVersions(version, current) <= 0) continue;
    return Update(version, name, '$_releases/download/v$version/$name', f[0]);
  }
  return null;
}

/// A step to show to the user: a text key with its values. [done] goes from
/// 0 to 1 and is null when it cannot be counted.
class Progress {
  const Progress(this.key, {this.args = const {}, this.done});
  final String key;
  final Map<String, Object> args;
  final double? done;
}

typedef OnProgress = void Function(Progress);

Progress downloadProgress(int received, int total) {
  String mb(int b) => (b / 1048576).toStringAsFixed(1).replaceAll('.', ',');
  if (total <= 0) {
    return Progress('update.downloading', args: {'got': mb(received)});
  }
  return Progress(
    'update.downloading_of',
    args: {'got': mb(received), 'total': mb(total)},
    done: (received / total).clamp(0.0, 1.0),
  );
}

/// An error with a text key that can be shown to the user.
class UpdateException implements Exception {
  UpdateException(this.key, [this.args = const {}]);
  final String key;
  final Map<String, Object> args;
  @override
  String toString() => '$key $args';
}

class HttpStatusException extends UpdateException {
  HttpStatusException(this.status)
    : super('update.error.status', {'status': status});
  final int status;
}

/// Downloads a file and resumes after a dropped connection. Only attempts in a
/// row that bring no data count towards giving up.
Future<List<int>> download(
  Uri uri, [
  OnProgress? onProgress,
  Duration pause = const Duration(seconds: 2),
]) async {
  var data = BytesBuilder(copy: false);
  var total = -1, failures = 0, packed = false;
  while (true) {
    final before = data.length;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      // unpacked below: GUGiK marks plain answers as gzip
      ..autoUncompress = false;
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.userAgentHeader, 'Miedza/$appVersion');
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      if (data.isNotEmpty) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=${data.length}-');
      }
      final response = await request.close();
      final resumed =
          response.statusCode == 206 &&
          (response.headers.value(HttpHeaders.contentRangeHeader) ?? '')
              .startsWith('bytes ${data.length}-');
      if (!resumed) {
        if (response.statusCode != 200) {
          throw HttpStatusException(response.statusCode);
        }
        data = BytesBuilder(copy: false); // the server sends it all again
        total = response.contentLength;
        packed =
            response.headers.value(HttpHeaders.contentEncodingHeader) == 'gzip';
      }
      await for (final part in response.timeout(const Duration(seconds: 60))) {
        data.add(part);
        onProgress?.call(downloadProgress(data.length, total));
      }
      if (total < 0 || data.length >= total) {
        final bytes = data.takeBytes();
        // really packed data starts with the gzip signature
        final gz =
            packed && bytes.length > 1 && bytes[0] == 31 && bytes[1] == 139;
        return gz ? gzip.decode(bytes) : bytes;
      }
      throw const HttpException('incomplete file');
    } catch (e) {
      if (e is! IOException && e is! TimeoutException) rethrow;
      failures = data.length > before ? 0 : failures + 1;
      if (failures >= 6) throw UpdateException('update.error.connection');
      onProgress?.call(const Progress('update.resuming'));
      await Future<void>.delayed(pause * (failures + 1));
    } finally {
      client.close(force: true);
    }
  }
}

Future<Update?> findUpdate() async {
  final List<int> sums;
  try {
    sums = await download(Uri.parse('$_releases/latest/download/SHA256SUMS'));
  } on HttpStatusException catch (e) {
    if (e.status == 404) return null; // no release
    rethrow;
  }
  return pickUpdate(utf8.decode(sums), Platform.operatingSystem, appVersion);
}

String get _linuxInstallDir =>
    p.join(Platform.environment['HOME'] ?? '', '.local', 'opt', 'miedza');

/// A sleeping phone drops the connection. If this fails, the download goes on.
Future<void> _keepAwake(bool on) async {
  try {
    await WakelockPlus.toggle(enable: on);
  } catch (_) {}
}

/// Downloads, verifies the checksum and starts the installation.
Future<void> installUpdate(Update u, [OnProgress? onProgress]) async {
  if (Platform.isLinux &&
      !p.isWithin(_linuxInstallDir, Platform.resolvedExecutable)) {
    throw UpdateException('update.error.not_installed');
  }
  onProgress?.call(const Progress('update.connecting'));
  await _keepAwake(true);
  final List<int> bytes;
  try {
    bytes = await download(Uri.parse(u.url), onProgress);
  } finally {
    await _keepAwake(false);
  }
  onProgress?.call(const Progress('update.checking_file'));
  if (sha256.convert(bytes).toString() != u.sha256sum) {
    throw UpdateException('update.error.damaged');
  }
  final dir = await (await getTemporaryDirectory()).createTemp('miedza-update');
  final file = File(p.join(dir.path, u.fileName));
  await file.writeAsBytes(bytes, flush: true);
  onProgress?.call(const Progress('update.installing'));

  if (Platform.isAndroid) {
    final result = await OpenFilex.open(
      file.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) {
      throw UpdateException('update.error.other', {'error': result.message});
    }
    return;
  }
  if (Platform.isWindows) {
    await Process.start(file.path, [
      '/SILENT',
      '/CLOSEAPPLICATIONS',
    ], mode: ProcessStartMode.detached);
    exit(0);
  }
  for (final cmd in [
    ['tar', '-xzf', file.path, '-C', dir.path],
    ['sh', p.join(dir.path, 'bundle', 'install.sh')],
  ]) {
    final r = await Process.run(cmd.first, cmd.sublist(1));
    if (r.exitCode != 0) {
      throw UpdateException('update.error.other', {'error': '${r.stderr}'});
    }
  }
  await Process.start(
    p.join(_linuxInstallDir, 'miedza'),
    [],
    mode: ProcessStartMode.detached,
  );
  exit(0);
}
