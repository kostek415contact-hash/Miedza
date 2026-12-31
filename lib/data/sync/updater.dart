import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../version.dart';

class Update {
  Update(
    this.version,
    this.fileName,
    this.url,
    this.sha256sum, {
    this.filesSha256,
  });
  final String version, fileName, url, sha256sum;

  /// Checksum of the list of files, when the release can be taken in parts.
  final String? filesSha256;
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

String _fileList(String version) => 'miedza-$version-linux.files';

typedef PartFile = ({String sha256sum, bool executable, String path});

/// Lines "checksum x|- path", written by tools/release.sh.
List<PartFile> parseFileList(String text) {
  final out = <PartFile>[];
  for (final line in const LineSplitter().convert(text)) {
    final m = RegExp(r'^([0-9a-f]{64}) ([x-]) (.+)$').firstMatch(line);
    if (m == null) throw const FormatException('file list');
    final path = m[3]!;
    // nothing may be written outside of the program's folder
    if (p.posix.isAbsolute(path) || p.posix.split(path).contains('..')) {
      throw const FormatException('file list');
    }
    out.add((sha256sum: m[1]!, executable: m[2] == 'x', path: path));
  }
  if (out.isEmpty) throw const FormatException('file list');
  return out;
}

/// Puts the new version together in [target]: files that did not change come
/// from [installed], the others are fetched, packed with gzip.
Future<void> assembleFiles(
  List<PartFile> files,
  Directory installed,
  Directory target,
  Future<List<int>> Function(String sha256sum, OnProgress onPart) fetch, [
  OnProgress? onProgress,
  Future<int> Function(String sha256sum)? sizeOf,
]) async {
  final changed = <PartFile>[];
  for (final f in files) {
    final to = File(p.join(target.path, f.path));
    await to.parent.create(recursive: true);
    final old = File(p.join(installed.path, f.path));
    if (await old.exists() &&
        sha256.convert(await old.readAsBytes()).toString() == f.sha256sum) {
      await old.copy(to.path);
    } else {
      changed.add(f);
    }
  }
  // the sizes are only for showing how far it got: without them it goes on
  var total = 0;
  if (sizeOf != null) {
    try {
      for (final f in changed) {
        final size = await sizeOf(f.sha256sum);
        if (size <= 0) throw const FormatException('size');
        total += size;
      }
    } catch (_) {
      total = 0;
    }
  }
  var before = 0;
  for (var i = 0; i < changed.length; i++) {
    final f = changed[i];
    var here = 0;
    void report(int bytes) {
      here = bytes;
      onProgress?.call(
        partsProgress(before + here, total, i + 1, changed.length),
      );
    }

    report(0);
    final packed = await fetch(f.sha256sum, (p) {
      if (p.received case final bytes?) {
        report(bytes);
      } else {
        onProgress?.call(p);
      }
    });
    before += packed.length > here ? packed.length : here;
    final bytes = gzip.decode(packed);
    if (sha256.convert(bytes).toString() != f.sha256sum) {
      throw const FormatException('damaged part');
    }
    final to = File(p.join(target.path, f.path));
    await to.writeAsBytes(bytes, flush: true);
    if (f.executable) await Process.run('chmod', ['+x', to.path]);
  }
}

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
    final list = RegExp(
      '^([0-9a-f]{64}) +\\*?${RegExp.escape(_fileList(version))}\$',
      multiLine: true,
    ).firstMatch(sums);
    return Update(
      version,
      name,
      '$_releases/download/v$version/$name',
      f[0],
      filesSha256: os == 'linux' ? list?.group(1) : null,
    );
  }
  return null;
}

/// The entries of CHANGELOG.md for the versions after [current] up to [latest].
String changesSince(String changelog, String current, String latest) {
  final out = <String>[];
  var wanted = false;
  for (final line in const LineSplitter().convert(changelog)) {
    final head = RegExp(r'^## (\d+\.\d+\.\d+)\s*$').firstMatch(line);
    if (head != null) {
      final version = head[1]!;
      wanted =
          compareVersions(version, current) > 0 &&
          compareVersions(version, latest) <= 0;
      if (wanted) out.add('${out.isEmpty ? '' : '\n'}$version');
    } else if (wanted && line.trim().isNotEmpty) {
      out.add(line.replaceFirst(RegExp(r'^- '), '• '));
    }
  }
  return out.join('\n');
}

/// What the update brings, empty when it cannot be told: the update itself
/// does not depend on it.
Future<String> findChanges(Update u) async {
  try {
    final bytes = await download(
      Uri.parse('$_releases/download/v${u.version}/CHANGELOG.md'),
    ).timeout(const Duration(seconds: 10));
    return changesSince(utf8.decode(bytes), appVersion, u.version);
  } catch (_) {
    return '';
  }
}

/// A step to show to the user: a text key with its values. [done] goes from
/// 0 to 1 and is null when it cannot be counted.
class Progress {
  const Progress(this.key, {this.args = const {}, this.done, this.received});
  final String key;

  /// Bytes fetched so far, while downloading.
  final int? received;
  final Map<String, Object> args;
  final double? done;
}

typedef OnProgress = void Function(Progress);

String _mb(int b) => (b / 1048576).toStringAsFixed(1).replaceAll('.', ',');

Progress downloadProgress(int received, int total) {
  if (total <= 0) {
    return Progress(
      'update.downloading',
      args: {'got': _mb(received)},
      received: received,
    );
  }
  return Progress(
    'update.downloading_of',
    args: {'got': _mb(received), 'total': _mb(total)},
    done: (received / total).clamp(0.0, 1.0),
    received: received,
  );
}

/// How far the update taken in parts got; [total] is 0 when not known.
Progress partsProgress(int received, int total, int n, int count) => Progress(
  'update.parts',
  args: {
    'got': _mb(received),
    if (total > 0) 'total': _mb(total),
    'n': n,
    'count': count,
  },
  done: total > 0 ? (received / total).clamp(0.0, 1.0) : (n - 1) / count,
);

/// The length of a file on the server, without fetching it.
Future<int> _sizeOf(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.headUrl(uri);
    request.headers.set(HttpHeaders.userAgentHeader, 'Miedza/$appVersion');
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    final response = await request.close().timeout(const Duration(seconds: 10));
    await response.drain<void>();
    return response.statusCode == 200 ? response.contentLength : 0;
  } finally {
    client.close(force: true);
  }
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
  if (Platform.isLinux && u.filesSha256 != null) {
    var assembled = false;
    final dir = await (await getTemporaryDirectory()).createTemp(
      'miedza-update',
    );
    final bundle = Directory(p.join(dir.path, 'bundle'));
    await _keepAwake(true);
    try {
      final release = '$_releases/download/v${u.version}';
      final list = await download(
        Uri.parse('$release/${_fileList(u.version)}'),
      );
      if (sha256.convert(list).toString() != u.filesSha256) {
        throw const FormatException('damaged list');
      }
      await assembleFiles(
        parseFileList(utf8.decode(list)),
        Directory(_linuxInstallDir),
        bundle,
        (hash, onPart) => download(Uri.parse('$release/part-$hash.gz'), onPart),
        onProgress,
        (hash) => _sizeOf(Uri.parse('$release/part-$hash.gz')),
      );
      assembled = true;
    } catch (_) {
      // the whole package below
    } finally {
      await _keepAwake(false);
    }
    if (assembled) {
      onProgress?.call(const Progress('update.installing'));
      await _installBundle(bundle);
    }
  }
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
  final r = await Process.run('tar', ['-xzf', file.path, '-C', dir.path]);
  if (r.exitCode != 0) {
    throw UpdateException('update.error.other', {'error': '${r.stderr}'});
  }
  await _installBundle(Directory(p.join(dir.path, 'bundle')));
}

/// Replaces the installed program with [bundle] and starts it again.
Future<void> _installBundle(Directory bundle) async {
  final r = await Process.run('sh', [p.join(bundle.path, 'install.sh')]);
  if (r.exitCode != 0) {
    throw UpdateException('update.error.other', {'error': '${r.stderr}'});
  }
  await Process.start(
    p.join(_linuxInstallDir, 'miedza'),
    [],
    mode: ProcessStartMode.detached,
  );
  exit(0);
}
