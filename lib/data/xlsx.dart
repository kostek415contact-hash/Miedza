import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml_events.dart';

/// The rows of the first worksheet of an .xlsx file, keyed by the titles of its
/// first row. Numbers stay as written in the file.
List<Map<String, String>> readXlsx(Uint8List bytes) {
  final rows = _rows(bytes);
  if (rows.isEmpty) return const [];
  final header = {
    for (final e in rows.first.entries) e.key: cleanCell(e.value),
  };
  return [
    for (final r in rows.skip(1))
      {for (final h in header.entries) h.value: cleanCell(r[h.key] ?? '')},
  ];
}

/// The same rows as lists of cells, for a sheet with a title above the table.
List<List<String>> readXlsxRows(Uint8List bytes) => [
  for (final r in _rows(bytes))
    [
      for (var i = 0; i <= r.keys.fold(-1, (a, b) => a > b ? a : b); i++)
        cleanCell(r[i] ?? ''),
    ],
];

/// Cells of every row by their zero-based column.
List<Map<int, String>> _rows(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  Iterable<XmlEvent> events(String name) {
    final file = zip.findFile(name);
    return file == null
        ? const []
        : parseEvents(utf8.decode(file.content as List<int>));
  }

  final shared = <String>[];
  var text = StringBuffer();
  var inText = false, phonetic = false;
  for (final e in events('xl/sharedStrings.xml')) {
    if (e is XmlStartElementEvent) {
      if (e.localName == 'si') text = StringBuffer();
      if (e.localName == 'si' && e.isSelfClosing) shared.add('');
      if (e.localName == 'rPh') phonetic = !e.isSelfClosing;
      if (e.localName == 't') inText = !e.isSelfClosing && !phonetic;
    } else if (e is XmlEndElementEvent) {
      if (e.localName == 't') inText = false;
      if (e.localName == 'rPh') phonetic = false;
      if (e.localName == 'si') shared.add(text.toString());
    } else if (inText && e is XmlTextEvent) {
      text.write(e.value);
    } else if (inText && e is XmlCDATAEvent) {
      text.write(e.value);
    }
  }

  final rows = <Map<int, String>>[];
  var row = <int, String>{};
  var column = 0;
  var type = '';
  var value = StringBuffer();
  var inValue = false;
  for (final e in events('xl/worksheets/sheet1.xml')) {
    if (e is XmlStartElementEvent) {
      if (e.localName == 'row') row = {};
      if (e.localName == 'c') {
        final attributes = {for (final a in e.attributes) a.name: a.value};
        column = _column(attributes['r'], row.length);
        type = attributes['t'] ?? '';
        value = StringBuffer();
      }
      if (e.localName == 'v' || e.localName == 't') inValue = !e.isSelfClosing;
    } else if (e is XmlEndElementEvent) {
      if (e.localName == 'v' || e.localName == 't') inValue = false;
      if (e.localName == 'c' && value.isNotEmpty) {
        row[column] = type == 's'
            ? shared[int.parse(value.toString())]
            : value.toString();
      }
      if (e.localName == 'row') rows.add(row);
    } else if (inValue && e is XmlTextEvent) {
      value.write(e.value);
    }
  }
  return rows;
}

/// Zero-based column of a reference such as "AB12".
int _column(String? reference, int fallback) {
  if (reference == null) return fallback;
  var n = 0;
  for (final c in reference.codeUnits) {
    if (c < 65 || c > 90) break;
    n = n * 26 + c - 64;
  }
  return n - 1;
}

String cleanCell(String value) =>
    value.replaceAll('_x000D_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
