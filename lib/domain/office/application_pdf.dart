/// The text of the application for payments as the agency's system prints it
/// to PDF: the table of declared areas and the titles of the map pages.
library;

import 'application_gml.dart';
import 'application_info.dart';
import '../fields/models.dart';

/// One row of the table of declared areas.
class DeclaredRow {
  const DeclaredRow({
    required this.label,
    required this.crop,
    required this.area,
    required this.parcelId,
    required this.number,
    this.codes = const [],
  });

  final String label, crop, parcelId, number;
  final Ares area;
  final List<String> codes;
}

/// A page with the map of the crops [labels] on the parcel [number].
class MapSheet {
  const MapSheet(this.page, this.labels, this.number);

  /// From zero.
  final int page;
  final List<String> labels;
  final String number;
}

class ApplicationPdf {
  const ApplicationPdf(
    this.season,
    this.rows,
    this.sheets, {
    required this.info,
    this.land = const {},
    this.catchCrops = const {},
  });

  final ApplicationInfo info;

  /// By the number of the parcel.
  final Map<String, DeclaredLand> land;

  /// The plants of the catch crops, by the letter of the crop.
  final Map<String, String> catchCrops;

  final int season;
  final List<DeclaredRow> rows;
  final List<MapSheet> sheets;
}

final _row = RegExp(
  r'(?<=\s)([A-Z]{1,3}\d{0,2})\s+([a-ząćęłńóśźż][^0-9]*?)\s+'
  r'(\d+)\s+(\d{2})\s+(\d{6}_\d\.\d{4})\s*\.\s*(?:AR_\d+\.)?(\d+(?:/\d+)?)\s+'
  r'\d+\s+\d{2}\s+([A-Z][A-Z_0-9]*(?:\s*,\s*[A-Z][A-Z_0-9]*)*)',
);

/// Throws FormatException for any other document.
ApplicationPdf readApplicationPdf(List<String> pages) {
  final flat = [for (final p in pages) p.replaceAll(RegExp(r'\s+'), ' ')];
  final all = flat.join(' ');
  final year = RegExp(r'NA ROK (\d{4})').firstMatch(all)?[1];
  final rows = [
    for (final m in _row.allMatches(all))
      DeclaredRow(
        label: m[1]!,
        crop: m[2]!.trim(),
        area: int.parse(m[3]!) * 100 + int.parse(m[4]!),
        parcelId: '${m[5]}.${m[6]}',
        number: m[6]!,
        codes: [for (final c in m[7]!.split(',')) c.trim()],
      ),
  ];
  if (year == null || rows.isEmpty) {
    throw const FormatException('not an application');
  }
  final sheets = <MapSheet>[];
  for (var i = 0; i < flat.length; i++) {
    final labels = RegExp(r'Numer producenta \d+ (.+?) Nr mapy')
        .firstMatch(flat[i])?[1];
    final number = RegExp(r'DzRef: (\d+(?:/\d+)?)').firstMatch(flat[i])?[1];
    // the maps of payments show every crop; the ones of eco-schemes repeat
    if (labels == null || number == null || !flat[i].contains('GU:')) continue;
    sheets.add(
      MapSheet(i, [for (final l in labels.split(',')) l.trim()], number),
    );
  }
  final season = int.parse(year);
  return ApplicationPdf(
    season,
    rows,
    sheets,
    info: _info(season, pages, all),
    land: _land(all, rows),
    catchCrops: _catchCrops(all, rows),
  );
}

/// The plant as the application words it, without what only the list needs.
String cropName(String declared) {
  final name = declared.replaceAll(' zwyczajna', '').trim();
  return name.isEmpty ? name : name[0].toUpperCase() + name.substring(1);
}

/// The table of parcels: where each lies and how much of it is farmed.
Map<String, DeclaredLand> _land(String all, List<DeclaredRow> rows) {
  final start = all.indexOf('DZIAŁKACH REFERENCYJNYCH');
  if (start < 0) return const {};
  final end = all.indexOf('Status wniosku', start);
  final table = all.substring(start, end < 0 ? all.length : end);
  final out = <String, DeclaredLand>{};
  for (final row in rows) {
    final precinct = row.parcelId.split('.');
    if (precinct.length < 2 || out.containsKey(row.number)) continue;
    // names, the number of the precinct, maybe of the sheet, the parcel, ha
    final number = RegExp.escape(row.number);
    final found = RegExp(
      r' \d+ ([a-ząćęłńóśźż]+(?:-[a-ząćęłńóśźż]+)?) ((?:(?! \d).)+?) '
      '${precinct[1]}'
      r' (?:(?:AR_)?\d+ )?'
      '$number'
      r' (\d+)[.,](\d{2})(?!\d)',
    ).firstMatch(table);
    if (found == null) continue;
    // the county in small letters, the commune, the precinct in capitals
    final words = found[2]!.split(' ');
    bool small(String w) => w == w.toLowerCase();
    bool capitals(String w) => w == w.toUpperCase() && w != w.toLowerCase();
    var first = 0;
    while (first < words.length && small(words[first])) {
      first++;
    }
    var last = words.length;
    while (last > first + 1 && capitals(words[last - 1])) {
      last--;
    }
    out[row.number] = DeclaredLand(
      area: int.parse(found[3]!) * 100 + int.parse(found[4]!),
      province: found[1]!,
      county: words.sublist(0, first).join(' '),
      commune: words.sublist(first, last).join(' '),
      precinct: words.sublist(last).join(' '),
    );
  }
  return out;
}

/// The column of catch crops in the table of carbon farming practices.
Map<String, String> _catchCrops(String all, List<DeclaredRow> rows) {
  final start = all.indexOf('E_MPW – wsiewki');
  if (start < 0) return const {};
  final end = all.indexOf('Status wniosku', start);
  var table = all.substring(start, end < 0 ? all.length : end);
  final number = RegExp(r' \d{9}-[A-Z]{3}-\d\d-\d{4}').firstMatch(table);
  if (number != null) table = table.substring(0, number.start);
  final out = <String, String>{};
  var from = 0;
  final starts = <(DeclaredRow, int, int)>[];
  for (final row in rows) {
    final head = RegExp(' ${row.label} ${RegExp.escape(row.crop)}(?= |\$)');
    final found = head.allMatches(table, from).firstOrNull;
    if (found == null) continue;
    starts.add((row, found.start, found.end));
    from = found.end;
  }
  for (var i = 0; i < starts.length; i++) {
    final (row, _, end) = starts[i];
    if (!row.codes.contains('E_MPW')) continue;
    final rest = table
        .substring(end, i + 1 < starts.length ? starts[i + 1].$2 : table.length)
        .trim();
    if (rest.isNotEmpty) out[row.label] = rest;
  }
  return out;
}

/// The number of the document, its state and the summary of payments.
ApplicationInfo _info(int season, List<String> pages, String all) {
  final footer = RegExp(
    r'((\d{9})-[A-Z]{3}-\d\d-\d{4}) Status wniosku: (.+?)(?= \d/\d| |$)',
  ).firstMatch(all);
  final payments = <({String name, int ares})>[];
  final lines = [
    for (final page in pages)
      for (final line in page.split('\n')) line.trim(),
  ];
  var summed = false;
  for (final line in lines) {
    if (line.startsWith('Sumaryczne powierzchnie') ||
        line.startsWith('Dane szczegółowe')) {
      // what was not declared is no payment
      summed = line.startsWith('Sumaryczne') && !line.contains('niezgłoszone');
      continue;
    }
    final row = summed
        ? RegExp(r'^(.*[^\d.,\s])\s+(\d+)[.,](\d{2})$').firstMatch(line)
        : null;
    if (row == null) continue;
    payments.add((
      // a variant is often the end of the name once more
      name: _once(row[1]!),
      ares: int.parse(row[2]!) * 100 + int.parse(row[3]!),
    ));
  }
  return ApplicationInfo(
    season: season,
    document: footer?[1] ?? '',
    producer: footer?[2] ?? '',
    status: footer?[3] ?? '',
    payments: payments,
    welfare: [
      for (final line in lines)
        if (line.startsWith('X Dobrostan ') ||
            line.startsWith('X Wsparcia dochodów') &&
                RegExp(r'do (krów|bydła|owiec|kóz)').hasMatch(line))
          if (!line.startsWith('X Dobrostan zwierząt')) line.substring(2),
    ],
  );
}

String _once(String name) {
  final words = name.split(' ');
  for (var n = words.length ~/ 2; n > 0; n--) {
    final tail = words.sublist(words.length - n).join(' ').toLowerCase();
    final head = words.sublist(0, words.length - n).join(' ');
    if (head.toLowerCase().contains(tail)) return head;
  }
  return name;
}
