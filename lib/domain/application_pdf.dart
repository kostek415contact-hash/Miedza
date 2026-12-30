/// The text of the application for payments as the agency's system prints it
/// to PDF: the table of declared areas and the titles of the map pages.
library;

import 'models.dart';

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
  const ApplicationPdf(this.season, this.rows, this.sheets);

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
  return ApplicationPdf(int.parse(year), rows, sheets);
}

/// The plant as the application words it, without what only the list needs.
String cropName(String declared) {
  final name = declared.replaceAll(' zwyczajna', '').trim();
  return name.isEmpty ? name : name[0].toUpperCase() + name.substring(1);
}
