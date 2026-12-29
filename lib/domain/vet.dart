import 'animals.dart';

/// One line of the withdrawal periods of a veterinary product.
typedef Withdrawal = ({
  String route,
  String animal,
  String tissue,
  String time,
});

class VetProduct {
  const VetProduct(
    this.name,
    this.strength,
    this.form,
    this.withdrawals, [
    this.common = '',
  ]);

  factory VetProduct.fromJson(Map<String, Object?> j) => VetProduct(
    j['name'] as String,
    j['strength'] as String? ?? '',
    j['form'] as String? ?? '',
    parseWithdrawals(j['periods'] as String? ?? ''),
    j['common'] as String? ?? '',
  );

  final String name, strength, form;

  /// The common name, often that of the active substance.
  final String common;

  /// Whether the typed text, in small letters, is in one of the names.
  bool matches(String typed) =>
      title.toLowerCase().contains(typed) ||
      common.toLowerCase().contains(typed);
  final List<Withdrawal> withdrawals;

  String get title => [name, strength].where((s) => s.isNotEmpty).join(' ');

  /// The lines about [species].
  List<Withdrawal> linesFor(Species species) => [
    for (final w in withdrawals)
      if (speciesOf(w.animal).contains(species)) w,
  ];

  /// The longest meat period in days and milk period in hours, over all routes;
  /// null when the register does not state a plain number.
  ({int? meatDays, int? milkHours}) periods(Species species) {
    int? meat, milk;
    var meatUnclear = false, milkUnclear = false;
    for (final w in linesFor(species)) {
      final tissue = w.tissue.toLowerCase();
      final isMilk = tissue.startsWith('mleko');
      if (!isMilk && !tissue.startsWith('tkanki')) continue;
      final hours = hoursIn(w.time);
      if (hours == null) {
        isMilk ? milkUnclear = true : meatUnclear = true;
      } else if (isMilk) {
        if (hours > (milk ?? -1)) milk = hours;
      } else {
        final days = (hours / 24).ceil();
        if (days > (meat ?? -1)) meat = days;
      }
    }
    return (
      meatDays: meatUnclear ? null : meat,
      milkHours: milkUnclear ? null : milk,
    );
  }
}

Set<Species> speciesOf(String animal) {
  final a = animal.toLowerCase();
  return {
    if (RegExp('bydł|bydl|krow|cielę|cielet|jałów').hasMatch(a)) Species.cattle,
    if (RegExp('świni|świń|prosi|tucznik|locha|lochy').hasMatch(a))
      Species.pigs,
    if (RegExp('owc|owiec|jagni|jagnię').hasMatch(a)) Species.sheep,
    if (RegExp('koz[aąyom]|kóz|koźl|koziol|kozioł').hasMatch(a)) Species.goats,
  };
}

/// "35 dni" or "60 godzin" as hours, also "zero"; null for anything with more
/// to it, which has to be read by a person.
int? hoursIn(String time) {
  final s = time.trim().toLowerCase();
  if (RegExp(r'^zero( dni| godzin)?\.?$').hasMatch(s)) return 0;
  final m = RegExp(
    r'^(\d+)\s*(dni|dzień|dób|doby|doba|godzin|godziny|godz\.?|h)\.?$',
  ).firstMatch(s);
  if (m == null) return null;
  final n = int.parse(m[1]!);
  return m[2]!.startsWith('g') || m[2] == 'h' ? n : n * 24;
}

/// "route - animal - tissue - time; ..." as the register writes it.
List<Withdrawal> parseWithdrawals(String text) => [
  for (final part in text.split(';'))
    if (part.split(' - ').map((s) => s.trim()).toList() case final f
        when f.length >= 4)
      (route: f[0], animal: f[1], tissue: f[2], time: f.sublist(3).join(' - ')),
];

/// Rows of a CSV file with quoted fields, which may hold line breaks.
List<List<String>> parseCsv(String text, [String separator = '|']) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c != '"') {
        field.write(c);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        field.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (c == '"' && field.isEmpty) {
      quoted = true;
    } else if (c == separator || c == '\n') {
      row.add(field.toString());
      field.clear();
      if (c == '\n') {
        rows.add(row);
        row = [];
      }
    } else if (c != '\r') {
      field.write(c);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) rows.add(row..add(field.toString()));
  return rows;
}

/// The veterinary products for cattle and pigs from the register of medicinal
/// products. Throws FormatException when the file does not look like it.
List<Map<String, String>> vetProducts(String csv, {int atLeast = 100}) {
  final rows = parseCsv(csv.replaceFirst('\uFEFF', ''));
  if (rows.isEmpty) throw const FormatException('empty register');
  int column(String part) {
    final i = rows.first.indexWhere((h) => h.toLowerCase().contains(part));
    if (i < 0) throw FormatException('no column $part');
    return i;
  }

  final name = column('nazwa produktu leczniczego');
  final kind = column('rodzaj preparatu');
  final periods = column('karencji');
  final common = rows.first.indexWhere(
    (h) => h.toLowerCase().contains('powszechnie'),
  );
  final strength = column('moc');
  final form = column('postać');
  String at(List<String> r, int i) => i < r.length ? r[i].trim() : '';
  final out = [
    for (final r in rows.skip(1))
      if (at(r, kind).toLowerCase().startsWith('wet') &&
          parseWithdrawals(at(r, periods))
              .any((w) => speciesOf(w.animal).isNotEmpty))
        {
          'name': at(r, name),
          'strength': at(r, strength),
          'form': at(r, form),
          'periods': at(r, periods),
          if (common >= 0) 'common': at(r, common),
        },
  ];
  if (out.length < atLeast) {
    throw const FormatException('unexpected register layout');
  }
  return out;
}
