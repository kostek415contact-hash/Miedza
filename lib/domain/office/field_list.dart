/// The list of field operations: one row, one thing done on one agricultural
/// parcel. The column titles are those of the sheet "Wykaz".
library;

import '../../l10n/strings.dart';

enum ListKind { work, sowing, fertilisation, spray, harvest }

class ListRow {
  const ListRow({
    required this.line,
    required this.season,
    required this.parcel,
    required this.date,
    required this.ares,
    required this.crop,
    required this.kind,
    this.label = '',
    this.catchCrop = false,
    this.action = '',
    this.product = '',
    this.dose = '',
    this.unit = '',
    this.scheme = '',
    this.note = '',
  });

  /// The row in the sheet, to say where something is wrong.
  final int line;
  final int season, ares;

  /// The full identifier of the cadastral parcel, or only its number.
  final String parcel;

  /// Letter of the agricultural parcel.
  final String label;
  final DateTime date;
  final String crop;
  final bool catchCrop;
  final ListKind kind;
  final String action, product, dose, unit, scheme, note;

  /// The number at the end of an identifier such as 123456_2.0001.213/1.
  String get number => parcel.split('.').last;
}

/// A date written in words or kept by the sheet as days since 1899.
DateTime? listDate(String text) {
  final words = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{4})$').firstMatch(text);
  if (words != null) {
    final d = int.parse(words[1]!), m = int.parse(words[2]!);
    final made = DateTime(int.parse(words[3]!), m, d);
    return made.month == m && made.day == d ? made : null;
  }
  final iso = DateTime.tryParse(text);
  if (iso != null) return DateTime(iso.year, iso.month, iso.day);
  final days = double.tryParse(text)?.floor();
  return days == null || days < 30000 || days > 80000
      ? null
      : DateTime(1899, 12, 30 + days);
}

/// Reads the rows under the titles. [wrong] gets the numbers of the rows which
/// could not be read. Throws [FormatException] when the titles are missing.
List<ListRow> readFieldList(List<List<String>> sheet, List<int> wrong) {
  final titles = [for (var i = 1; i <= 14; i++) t('list.column$i')];
  if (sheet.isEmpty) throw const FormatException('field list');
  final at = {
    for (var i = 0; i < sheet.first.length; i++) sheet.first[i].trim(): i,
  };
  if (!titles.every(at.containsKey)) throw const FormatException('field list');
  final kinds = {for (final k in ListKind.values) t('list.kind.${k.name}'): k};
  final out = <ListRow>[];
  for (var n = 1; n < sheet.length; n++) {
    final row = sheet[n];
    String cell(int column) {
      final i = at[titles[column - 1]]!;
      return i < row.length ? row[i].trim() : '';
    }

    if (row.every((c) => c.trim().isEmpty)) continue;
    final season = double.tryParse(cell(1))?.round();
    final date = listDate(cell(4));
    final ha = double.tryParse(cell(5).replaceAll(',', '.'));
    final kind = kinds[cell(8)];
    final dose = double.tryParse(cell(11).replaceAll(',', '.'));
    final needsProduct =
        kind == ListKind.spray || kind == ListKind.fertilisation;
    if (season == null ||
        date == null ||
        ha == null ||
        ha <= 0 ||
        kind == null ||
        cell(2).isEmpty ||
        cell(6).isEmpty ||
        needsProduct && (cell(10).isEmpty || dose == null)) {
      wrong.add(n + 1);
      continue;
    }
    out.add(
      ListRow(
        line: n + 1,
        season: season,
        parcel: cell(2),
        label: cell(3),
        date: date,
        ares: (ha * 100).round(),
        crop: cell(6),
        catchCrop: cell(7) == t('list.catch'),
        kind: kind,
        action: cell(9),
        product: cell(10),
        // the sheet keeps 2 as "2" and 0.8 as "0.8"
        dose: dose == null
            ? ''
            : '$dose'.replaceAll(RegExp(r'\.0$'), '').replaceAll('.', ','),
        unit: cell(12),
        scheme: cell(13),
        note: cell(14),
      ),
    );
  }
  return out;
}
