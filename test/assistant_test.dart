import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/ai/ai_engine.dart';
import 'package:miedza/domain/assistant/assistant.dart';
import 'package:miedza/l10n/pl.dart';
import 'package:miedza/ui/office/law_page.dart';

/// Stands in for llama-server: the same switches, health and answers.
const _fake = r'''#!/usr/bin/env python3
import http.server, json, os, sys
port = int(sys.argv[sys.argv.index('--port') + 1])
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        self.send_response(200); self.end_headers()
    def do_POST(self):
        if self.headers['Authorization'] != 'Bearer ' + os.environ['LLAMA_API_KEY']:
            self.send_response(401); self.end_headers(); return
        ask = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        self.send_response(200); self.end_headers()
        said = ask['messages'][-1]['content']
        if 'response_format' in ask:
            words = [json.dumps({'entries': [{'kind': 'mowing', 'text': said,
                'crop': '', 'parcel': '', 'product': ''}]})]
        elif isinstance(said, list):
            words = [said[0]['image_url']['url'][:23], said[1]['text']]
        else:
            words = ['Zażółć ', said]
        for word in words:
            line = json.dumps({'choices': [{'delta': {'content': word}}]})
            self.wfile.write(('data: ' + line + '\n\n').encode())
        self.wfile.write(b'data: [DONE]\n\n')
http.server.HTTPServer(('127.0.0.1', port), H).serve_forever()
''';

void main() {
  test('every rule and term has its texts', () {
    for (final key in lawTopics.keys) {
      for (final k in [key, '$key.plain', '$key.app']) {
        expect(polish, contains(k));
      }
    }
    for (final term in lawTerms) {
      expect(polish, contains('term.$term'));
      expect(polish, contains('term.$term.title'));
    }
  });

  test('reads streamed words and nothing else', () {
    expect(
      streamedText('data: {"choices":[{"delta":{"content":"tak"}}]}'),
      'tak',
    );
    for (final other in [
      '',
      'data: [DONE]',
      'data: {"choices":[]}',
      'data: {"choices":[{"delta":{}}]}',
      'data: {broken',
    ]) {
      expect(streamedText(other), isNull, reason: other);
    }
  });

  test('entries hold only what the farmer said', () {
    const sentence =
        'wczoraj zaorałem pod rzepak a dziś opryskałem pszenicę na działce 236 '
        'Mospilanem 0,2 kg';
    Map<String, String> entry(
      String kind,
      String text, [
      String product = '',
    ]) => {
      'kind': kind,
      'text': text,
      'crop': 'pszenica',
      'parcel': '236',
      'product': product,
    };
    final read = readEntries(
      'Oto wpisy: ${jsonEncode({
        'entries': [entry('ploughing', 'wczoraj zaorałem pod rzepak'), entry('spray', 'dziś opryskałem pszenicę 5 l', 'Roundup'), entry('spray', 'opryskałem pszenicę na działce 236 Mospilanem 0,2 kg', 'Mospilan'), entry('flying', 'dziś')],
      })}',
      sentence,
    );
    expect(read, hasLength(3));
    expect(read[0].kind, 'ploughing');
    // made up words are not taken over
    expect(read[1].text, isEmpty);
    expect(read[1].product, isEmpty);
    expect(read[2].product, 'Mospilan');
    expect(read[2].parcel, '236');
    expect(readEntries('nie wiem', sentence), isEmpty);
    expect(readEntries('{"entries": 5}', sentence), isEmpty);
  });

  test('facts stop before the memory of the model runs out', () {
    expect(trimFacts(List.filled(100, 'x' * 9), limit: 50).length, 50);
  });

  test('takes the server of this system from the newest release', () {
    Map<String, Object> asset(String name) => {
      'name': name,
      'browser_download_url': 'https://example.org/$name',
      'digest': 'sha256:abc',
    };
    final releases = jsonEncode([
      {
        'assets': [asset('llama-ui.tar.gz')],
      },
      {
        'assets': [
          asset('llama-b2-bin-ubuntu-arm64.tar.gz'),
          asset('llama-b2-bin-ubuntu-x64.tar.gz'),
          asset('llama-b2-bin-ubuntu-vulkan-x64.tar.gz'),
          asset('llama-b2-bin-win-cpu-x64.zip'),
          asset('llama-b2-bin-win-vulkan-x64.zip'),
        ],
      },
    ]);
    String? name(String os, bool graphics) =>
        pickEngine(releases, enginePattern(os, graphics: graphics))?.name;
    expect(name('linux', false), 'llama-b2-bin-ubuntu-x64.tar.gz');
    expect(name('linux', true), 'llama-b2-bin-ubuntu-vulkan-x64.tar.gz');
    expect(name('windows', false), 'llama-b2-bin-win-cpu-x64.zip');
    expect(name('windows', true), 'llama-b2-bin-win-vulkan-x64.zip');
    expect(
      pickEngine(releases, enginePattern('linux', graphics: false))!.sha256sum,
      'abc',
    );
  });

  test('finds a server installed in the system', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/llama-server').writeAsStringSync('');
    final path = Platform.isWindows ? 'x;${dir.path}' : '/none:${dir.path}';
    expect(await findOnPath(path, 'llama-server'), endsWith('llama-server'));
    expect(await findOnPath(path, 'other'), isNull);
  });

  test('finds a server built in the home folder', () async {
    final home = Directory.systemTemp.createTempSync();
    addTearDown(() => home.deleteSync(recursive: true));
    File('${home.path}/.unsloth/llama.cpp/build/bin/llama-server')
        .createSync(recursive: true);
    final found = await findInFolders(usualPlaces(home.path), 'llama-server');
    expect(found, contains('.unsloth'));
  });

  test('a broken download goes on where it stopped', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    String? range;
    server.listen((request) {
      range = request.headers.value('range');
      request.response.statusCode = range == null ? 200 : 206;
      request.response.contentLength = range == null ? 6 : 3;
      request.response.write(range == null ? 'abcdef' : 'def');
      request.response.close();
    });
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() {
      server.close();
      dir.deleteSync(recursive: true);
    });
    final file = File('${dir.path}/model');
    File('${file.path}.part').writeAsStringSync('abc');
    await fetchFile(Uri.parse('http://127.0.0.1:${server.port}/m'), file);
    expect(range, 'bytes=3-');
    expect(file.readAsStringSync(), 'abcdef');
  });

  test('one download for a file, however many ask for it', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var asked = 0;
    server.listen((request) {
      asked++;
      request.response.write('abc');
      request.response.close();
    });
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() {
      server.close();
      dir.deleteSync(recursive: true);
    });
    final file = File('${dir.path}/model');
    final url = Uri.parse('http://127.0.0.1:${server.port}/m');
    await Future.wait([fetchFile(url, file), fetchFile(url, file)]);
    expect(asked, 1);
    expect(file.readAsStringSync(), 'abc');
  });

  test('starts the server, asks it and stops it', () async {
    final dir = Directory.systemTemp.createTempSync();
    final engine = AiEngine.instance..home = dir;
    addTearDown(() {
      engine
        ..stop()
        ..home = null;
      dir.deleteSync(recursive: true);
    });
    final own = File('${dir.path}/server')..writeAsStringSync(_fake);
    Process.runSync('chmod', ['+x', own.path]);
    File('${dir.path}/${AiModel.small.file}').writeAsStringSync('GGUF');
    expect(await engine.hasModel(AiModel.small), isTrue);
    await engine.start(AiModel.small, own: own.path);
    expect(await engine.ask('', 'gęś').join(), 'Zażółć gęś');
    expect(
      readEntries(
        await engine.entries('', 'skosiłem łąkę'),
        'skosiłem łąkę',
      ).single.kind,
      'mowing',
    );
    // pictures need both files of their model
    expect(await engine.hasModel(AiModel.vision, file: own.path), isFalse);
    for (final name in AiModel.vision.files) {
      File('${dir.path}/$name').writeAsStringSync('GGUF');
    }
    expect(await engine.hasModel(AiModel.vision), isTrue);
    await engine.start(AiModel.vision, own: own.path);
    expect(
      await engine.look([1, 2, 3], 'co?').join(),
      'data:image/jpeg;base64,co?',
    );
  }, skip: !Platform.isLinux);
}
