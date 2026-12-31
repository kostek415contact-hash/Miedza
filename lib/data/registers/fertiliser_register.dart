/// The ministry's list of fertilisers allowed on the market: their names.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'register_update.dart';
import '../sync/updater.dart';
import '../imports/xlsx.dart';

const fertiliserPage =
    'https://www.gov.pl/web/rolnictwo/'
    'wykaz-nawozow-i-srodkow-wspomagajacych-uprawe-roslin';

final fertiliserFile = RegExp(r'Rejestr_NAWOZY[^<"]*\.xlsx');

/// The names of the column headed "nazwa …", wherever the heading row is.
/// Throws FormatException when the sheet does not look like such a list.
List<String> fertiliserNames(List<List<String>> rows, {int atLeast = 100}) {
  for (var i = 0; i < rows.length && i < 20; i++) {
    final titles = [for (final c in rows[i]) c.toLowerCase()];
    var column = titles.indexWhere(
      (c) =>
          c.contains('nazwa') && (c.contains('nawoz') || c.contains('handl')),
    );
    if (column < 0) column = titles.indexWhere((c) => c.startsWith('nazwa'));
    if (column < 0) continue;
    final names = {
      for (final r in rows.skip(i + 1))
        if (column < r.length && r[column].length > 1) r[column],
    }.toList()..sort();
    if (names.length >= atLeast) return names;
  }
  throw const FormatException('unexpected register layout');
}

List<String> _parse(Uint8List bytes) => fertiliserNames(readXlsxRows(bytes));

/// Downloads the current list from gov.pl.
Future<List<String>> downloadFertilisers([OnProgress? onProgress]) async {
  final html = utf8.decode(
    await download(Uri.parse(fertiliserPage)),
    allowMalformed: true,
  );
  final found =
      findAttachment(html, fertiliserFile) ??
      (throw const FormatException('no file on the page'));
  final bytes = await download(found.url, onProgress);
  return compute(_parse, Uint8List.fromList(bytes));
}
