import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

import '../../domain/system/calls.dart';
import '../sync/updater.dart';

const schedulePage =
    'https://www.gov.pl/web/arimr/'
    'harmonogram-naborow-wnioskow-ps-wpr-na-lata-2023-2027';

/// A date that moved since the previous download.
typedef Moved = ({String name, DateTime was, DateTime now});

/// What was last read, kept on this device only.
class Schedule {
  const Schedule(this.fetched, this.calls, this.moved);

  final DateTime fetched;
  final List<Call> calls;
  final List<Moved> moved;

  static Schedule? load(File file) {
    try {
      final j = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      return Schedule(
        DateTime.parse(j['fetched'] as String),
        [for (final c in j['calls'] as List) Call.fromJson((c as Map).cast())],
        [
          for (final m in j['moved'] as List)
            (
              name: (m as Map)['name'] as String,
              was: DateTime.parse(m['was'] as String),
              now: DateTime.parse(m['now'] as String),
            ),
        ],
      );
    } catch (_) {
      return null; // none yet, or damaged: it is downloaded again
    }
  }

  void save(File file) => file.writeAsStringSync(
    jsonEncode({
      'fetched': fetched.toIso8601String(),
      'calls': [for (final c in calls) c.toJson()],
      'moved': [
        for (final m in moved)
          {
            'name': m.name,
            'was': m.was.toIso8601String(),
            'now': m.now.toIso8601String(),
          },
      ],
    }),
    flush: true,
  );

  /// [calls] read now, with what moved against [old]. Without a new change the
  /// earlier ones stay visible.
  static Schedule after(Schedule? old, List<Call> calls, DateTime now) {
    final before = {for (final c in old?.calls ?? <Call>[]) c.id: c};
    final moved = <Moved>[
      for (final c in calls)
        if (before[c.id] case final b? when b.closes != c.closes)
          (name: c.name, was: b.closes, now: c.closes),
    ];
    return Schedule(now, calls, moved.isEmpty ? old?.moved ?? [] : moved);
  }
}

Future<String> _pdfText(Uint8List bytes) async {
  await pdfrxFlutterInitialize();
  final document = await PdfDocument.openData(bytes);
  try {
    final text = StringBuffer();
    for (final page in document.pages) {
      text.writeln((await page.loadText())?.fullText ?? '');
    }
    return text.toString().replaceAll('\r', '');
  } finally {
    await document.dispose();
  }
}

Future<List<Call>> _fetch() async {
  final html = utf8.decode(
    await download(Uri.parse(schedulePage)),
    allowMalformed: true,
  );
  final url = findSchedule(html, schedulePage);
  if (url == null) {
    throw const FormatException('Na stronie ARiMR nie ma pliku z terminami');
  }
  return parseCalls(await _pdfText(Uint8List.fromList(await download(url))));
}

/// Downloads the current calls. Replaceable in tests.
Future<List<Call>> Function() fetchCalls = _fetch;
