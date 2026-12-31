/// The model running on this computer: the llama.cpp server is fetched and
/// started by the app and answers only on this machine.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/assistant/assistant.dart';

const _hub = 'https://huggingface.co';

/// A model to choose: Bielik speaks Polish, Qwen3-VL also sees pictures
/// (both Apache 2.0).
enum AiModel {
  small(
    '$_hub/second-state/Bielik-1.5B-v3.0-Instruct-GGUF/resolve/main',
    'Bielik-1.5B-v3.0-Instruct-Q4_K_M.gguf',
    973,
  ),
  large(
    '$_hub/second-state/Bielik-4.5B-v3.0-Instruct-GGUF/resolve/main',
    'Bielik-4.5B-v3.0-Instruct-Q4_K_M.gguf',
    2880,
  ),
  vision(
    '$_hub/Qwen/Qwen3-VL-2B-Instruct-GGUF/resolve/main',
    'Qwen3VL-2B-Instruct-Q4_K_M.gguf',
    1560,
    eyes: 'mmproj-Qwen3VL-2B-Instruct-Q8_0.gguf',
  );

  const AiModel(this.base, this.file, this.megabytes, {this.eyes});
  final String base, file;

  /// Of all its files together.
  final int megabytes;

  /// The part which reads pictures.
  final String? eyes;

  List<String> get files => [file, ?eyes];
}

/// The server files of a release which fit this system.
RegExp enginePattern(String os, {required bool graphics}) {
  final card = graphics ? 'vulkan-' : '';
  return os == 'windows'
      ? RegExp(
          '^llama-b\\d+-bin-win-${graphics ? 'vulkan' : 'cpu'}-x64\\.zip\$',
        )
      : RegExp('^llama-b\\d+-bin-ubuntu-${card}x64\\.tar\\.gz\$');
}

/// The newest matching file among the releases GitHub lists.
({String name, Uri url, String? sha256sum})? pickEngine(
  String body,
  RegExp pattern,
) {
  for (final release in jsonDecode(body) as List) {
    for (final a in (release as Map)['assets'] as List) {
      final name = (a as Map)['name'] as String;
      if (!pattern.hasMatch(name)) continue;
      final digest = a['digest'] as String?;
      return (
        name: name,
        url: Uri.parse(a['browser_download_url'] as String),
        sha256sum: digest != null && digest.startsWith('sha256:')
            ? digest.substring(7)
            : null,
      );
    }
  }
  return null;
}

/// The first file called [name] in the folders of [path].
Future<String?> findOnPath(String path, String name) async {
  for (final dir in path.split(Platform.isWindows ? ';' : ':')) {
    if (dir.isEmpty) continue;
    final file = File(p.join(dir, name));
    if (await file.exists()) return file.path;
  }
  return null;
}

/// Where llama.cpp usually ends up when built or unpacked by hand. A program
/// started from the menu often does not see these in PATH.
List<String> usualPlaces(String home) => [
  if (home.isNotEmpty) ...[
    for (final base in [
      'llama.cpp',
      '.unsloth/llama.cpp',
      'Pobrane/llama.cpp',
      'Downloads/llama.cpp',
    ]) ...[
      p.join(home, base, 'build', 'bin'),
      p.join(home, base, 'build', 'bin', 'Release'),
      p.join(home, base),
    ],
    p.join(home, '.local', 'bin'),
  ],
  '/usr/local/bin',
  '/usr/bin',
  '/opt/llama.cpp/bin',
];

/// The first file called [name] in [folders].
Future<String?> findInFolders(Iterable<String> folders, String name) async {
  for (final dir in folders) {
    final file = File(p.join(dir, name));
    if (await file.exists()) return file.path;
  }
  return null;
}

typedef Received = void Function(int bytes, int? total);

/// Downloads under way, by the file they make.
final _fetching = <String, Future<void>>{};

/// Fetches [url] to [to], going on where an earlier try stopped. A second call
/// for the same file waits for the first one, also after the page which began
/// it was left.
Future<void> fetchFile(Uri url, File to, [Received? onBytes]) =>
    _fetching[to.path] ??= _fetch(url, to, onBytes).whenComplete(() {
      _fetching.remove(to.path);
    });

Future<void> _fetch(Uri url, File to, Received? onBytes) async {
  final part = File('${to.path}.part');
  await to.parent.create(recursive: true);
  var have = await part.exists() ? await part.length() : 0;
  final client = HttpClient();
  try {
    final request = await client.getUrl(url);
    request.headers.set(HttpHeaders.userAgentHeader, 'Miedza');
    if (have > 0) request.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
    final response = await request.close();
    if (response.statusCode == HttpStatus.ok) {
      have = 0;
    } else if (response.statusCode != HttpStatus.partialContent) {
      // the part may be longer than the file on the server now
      if (await part.exists()) await part.delete();
      throw HttpException('${response.statusCode}', uri: url);
    }
    final total = response.contentLength < 0
        ? null
        : have + response.contentLength;
    final out = part.openWrite(
      mode: have > 0 ? FileMode.append : FileMode.write,
    );
    try {
      var got = have;
      await for (final chunk in response) {
        out.add(chunk);
        got += chunk.length;
        onBytes?.call(got, total);
        await out.flush();
      }
    } finally {
      await out.close();
    }
    if (total != null && await part.length() != total) {
      throw const HttpException('incomplete');
    }
    await part.rename(to.path);
  } finally {
    client.close();
  }
}

class AiEngine {
  AiEngine._();
  static final instance = AiEngine._();

  bool get phone => Platform.isAndroid;

  bool get supported => Platform.isLinux || Platform.isWindows || phone;

  Process? _server;
  AiModel? _running;
  int _port = 0;
  String _key = '';
  Timer? _idle;

  /// Set by tests in place of the folder of the app.
  Directory? home;

  Future<Directory> get folder async =>
      home ??
      Directory(p.join((await getApplicationSupportDirectory()).path, 'ai'));

  Future<File> modelFile(AiModel model) async =>
      File(p.join((await folder).path, model.file));

  /// Whether all files are there. [file] is the user's own model, which takes
  /// the place of a text one.
  Future<bool> hasModel(AiModel model, {String file = ''}) async {
    if (file.isNotEmpty && model.eyes == null) return File(file).exists();
    final dir = (await folder).path;
    for (final name in model.files) {
      if (!await File(p.join(dir, name)).exists()) return false;
    }
    return true;
  }

  /// Where Android unpacks the programs the APK holds.
  Future<String?> get _packed async {
    try {
      return await const MethodChannel('miedza/ai')
          .invokeMethod<String>('libraries');
    } on Object {
      return null;
    }
  }

  String get _binaryName =>
      Platform.isWindows ? 'llama-server.exe' : 'llama-server';

  /// The server to start: the one the user pointed to, else the fetched one,
  /// else one installed in the system.
  Future<String?> serverPath(String own) async {
    if (phone) {
      // a phone runs only what came inside the app
      final dir = await _packed;
      if (dir == null) return null;
      final file = File(p.join(dir, 'libllama_server.so'));
      return await file.exists() ? file.path : null;
    }
    if (own.isNotEmpty) return await File(own).exists() ? own : null;
    final dir = Directory(p.join((await folder).path, 'engine'));
    if (await dir.exists()) {
      await for (final f in dir.list(recursive: true, followLinks: false)) {
        if (f is File && p.basename(f.path) == _binaryName) return f.path;
      }
    }
    return await findOnPath(Platform.environment['PATH'] ?? '', _binaryName) ??
        await findInFolders(
          usualPlaces(
            Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ??
                '',
          ),
          _binaryName,
        );
  }

  Future<void> downloadModel(AiModel model, [Received? onBytes]) async {
    final dir = (await folder).path;
    for (final name in model.files) {
      final file = File(p.join(dir, name));
      if (await file.exists()) continue;
      await fetchFile(Uri.parse('${model.base}/$name'), file, onBytes);
      final head = await file.openRead(0, 4).first;
      if (ascii.decode(head, allowInvalid: true) != 'GGUF') {
        await file.delete();
        throw const FormatException('gguf');
      }
    }
  }

  /// Fetches the newest llama.cpp server from its releases on GitHub.
  Future<void> downloadEngine({
    required bool graphics,
    Received? onBytes,
  }) async {
    stop();
    final client = HttpClient();
    final String body;
    try {
      final request = await client.getUrl(
        Uri.parse(
          'https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=15',
        ),
      );
      request.headers.set(HttpHeaders.userAgentHeader, 'Miedza');
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('${response.statusCode}');
      }
      body = await response.transform(utf8.decoder).join();
    } finally {
      client.close();
    }
    final found = pickEngine(
      body,
      enginePattern(Platform.operatingSystem, graphics: graphics),
    );
    if (found == null) throw const FormatException('release');
    final base = await folder;
    final archive = File(p.join(base.path, found.name));
    await fetchFile(found.url, archive, onBytes);
    if (found.sha256sum case final sum?) {
      final got = await sha256.bind(archive.openRead()).first;
      if (got.toString() != sum) {
        await archive.delete();
        throw const FormatException('checksum');
      }
    }
    final target = Directory(p.join(base.path, 'engine'));
    if (await target.exists()) await target.delete(recursive: true);
    await target.create(recursive: true);
    // the tar of both systems also keeps the links between the libraries
    final done = await Process.run('tar', [
      '-xf',
      archive.path,
      '-C',
      target.path,
    ]);
    await archive.delete();
    if (done.exitCode != 0) throw FormatException('tar: ${done.stderr}');
  }

  Future<void> delete(AiModel model) async {
    stop();
    final dir = (await folder).path;
    for (final name in model.files) {
      for (final file in [name, '$name.part']) {
        final f = File(p.join(dir, file));
        if (await f.exists()) await f.delete();
      }
    }
  }

  /// Starts the server with [model] and waits until it answers.
  Future<void> start(
    AiModel model, {
    String own = '',
    String file = '',
    bool graphics = false,
  }) async {
    if (_server != null && _running == model) return;
    stop();
    final binary = await serverPath(own);
    if (binary == null) throw const FormatException('engine');
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _port = free.port;
    await free.close();
    final random = Random.secure();
    _key = base64Url.encode(List.generate(24, (_) => random.nextInt(256)));
    final dir = (await folder).path;
    final eyes = model.eyes;
    final server = await Process.start(
      binary,
      [
        '-m',
        file.isEmpty || eyes != null ? p.join(dir, model.file) : file,
        if (eyes != null) ...[
          '--mmproj',
          p.join(dir, eyes),
          '--image-max-tokens',
          '1024',
        ],
        '--host',
        '127.0.0.1',
        '--port',
        '$_port',
        '-c',
        phone ? '3072' : '4096',
        // one conversation gets the whole context
        '-np',
        '1',
        if (phone) ...['-t', '4'],
        if (graphics) ...['-ngl', '99'],
      ],
      // the key is not put where other programs could read it from the list
      environment: {
        'LLAMA_API_KEY': _key,
        if (!Platform.isWindows)
          'LD_LIBRARY_PATH': [
            p.dirname(binary),
            ?Platform.environment['LD_LIBRARY_PATH'],
          ].join(':'),
      },
    );
    _server = server;
    _running = model;
    var last = '';
    for (final stream in [server.stdout, server.stderr]) {
      stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen((text) => last = text);
    }
    var ended = false;
    unawaited(
      server.exitCode.then((_) {
        ended = true;
        if (identical(_server, server)) _server = null;
      }),
    );
    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    try {
      for (var i = 0; i < 360; i++) {
        if (ended) throw FormatException('start: ${last.trim()}');
        try {
          final response = await (await client.getUrl(
            Uri.parse('http://127.0.0.1:$_port/health'),
          )).close();
          await response.drain<void>();
          if (response.statusCode == 200) return;
        } on SocketException {
          // not listening yet
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      stop();
      throw const FormatException('start: timeout');
    } finally {
      client.close();
    }
  }

  /// The answer to [question], word by word.
  Stream<String> ask(String facts, String question) =>
      _chat(assistantPrompt(facts), question, phone ? 300 : 500);

  /// What the picture model says about [picture].
  Stream<String> look(List<int> picture, String question) => _chat(
    picturePrompt,
    [
      {
        'type': 'image_url',
        'image_url': {'url': 'data:image/jpeg;base64,${base64Encode(picture)}'},
      },
      {'type': 'text', 'text': question},
    ],
    phone ? 250 : 400,
  );

  /// The entries a longer sentence holds, as the model reads them: JSON which
  /// the caller checks against the sentence.
  Future<String> entries(String instruction, String sentence) =>
      _chat(instruction, sentence, 400, schema: entriesSchema).join();

  Stream<String> _chat(
    String system,
    Object content,
    int tokens, {
    Map<String, Object>? schema,
  }) async* {
    _idle?.cancel();
    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    try {
      final request = await client.postUrl(
        Uri.parse('http://127.0.0.1:$_port/v1/chat/completions'),
      );
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_key');
      final body = utf8.encode(
        jsonEncode({
          'messages': [
            {'role': 'system', 'content': system},
            {'role': 'user', 'content': content},
          ],
          'stream': true,
          'temperature': schema == null ? 0.2 : 0,
          'max_tokens': tokens,
          if (schema != null)
            'response_format': {'type': 'json_object', 'schema': schema},
        }),
      );
      request.contentLength = body.length;
      request.add(body);
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('${response.statusCode}');
      }
      await for (final line
          in response.transform(utf8.decoder).transform(const LineSplitter())) {
        if (streamedText(line) case final text?) yield text;
      }
    } finally {
      client.close(force: true);
      // the memory is given back after a while without questions
      _idle = Timer(Duration(minutes: phone ? 3 : 10), stop);
    }
  }

  void stop() {
    _idle?.cancel();
    _server?.kill();
    _server = null;
    _running = null;
  }
}
