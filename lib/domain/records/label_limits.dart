/// Limits of one crop as written on a label. A null field was not found.
class LabelLimits {
  const LabelLimits({
    this.maxDose,
    this.doseUnit = '',
    this.maxCount,
    this.intervalDays,
    this.waterFrom,
    this.waterTo,
  });

  /// Largest single dose, in [doseUnit].
  final double? maxDose;
  final String doseUnit;

  /// Treatments allowed in one season.
  final int? maxCount;

  /// Days that must pass between two treatments.
  final int? intervalDays;

  /// Recommended spray liquid in l/ha.
  final int? waterFrom, waterTo;

  bool get isEmpty =>
      maxDose == null &&
      maxCount == null &&
      intervalDays == null &&
      waterFrom == null;
}

final _pageHeader = RegExp(r'^\s*(Etykieta środka.*|-?\s*\d+\s*-?)\s*$');
final _dose = RegExp(
  r'Maksymalna[^:]{0,90}?dawka[^:]{0,90}:\s*(\d+(?:[,.]\d+)?)\s*(l|kg|ml|g)\s*/\s*ha',
  caseSensitive: false,
);
final _doseStart = RegExp(r'^Maksymalna.{0,40}dawka', caseSensitive: false);
final _count = RegExp(
  r'Maksymalna liczba zabiegów[^:]{0,60}:\s*(\d+)',
  caseSensitive: false,
);
final _interval = RegExp(
  r'(?:Odstęp|odstęp)[^:]{0,60}zabiegami\s*:\s*[^\d.]{0,30}(\d+)\s*(?:-\s*\d+\s*)?dni',
);
final _water = RegExp(
  r'ilość (?:wody|cieczy)[^:]{0,40}:\s*(\d+)(?:\s*[-–]\s*(\d+))?\s*l\s*/\s*ha',
  caseSensitive: false,
);
final _capitals = RegExp(
  r'^[^a-ząćęłńóśźż]*[A-ZĄĆĘŁŃÓŚŹŻ]{4}[^a-ząćęłńóśźż]*$',
);

bool _isHeading(String line, String crop) {
  if (line.length > 90 || line.contains(':') || line.endsWith('.')) {
    return false;
  }
  return line
      .toLowerCase()
      .split(RegExp(r'[,;()]| i | oraz '))
      .map((item) => item.trim())
      .any(
        (item) =>
            item == crop ||
            // "żyto" also means "żyto ozime"
            (item.isNotEmpty &&
                !item.contains(' ') &&
                crop.startsWith('$item ')),
      );
}

/// Reads the limits from the parts of a label headed by [crop]. A crop can have
/// several parts, one per group of pests: then the fewest treatments and the
/// longest interval are kept.
LabelLimits parseLabelLimits(String label, String crop) {
  final wanted = crop.trim().toLowerCase();
  final lines = [
    for (final line in label.split('\n'))
      if (line.trim().isNotEmpty && !_pageHeader.hasMatch(line))
        line.trim().replaceAll(RegExp(r'\s+'), ' '),
  ];
  double? maxDose;
  var unit = '';
  int? count, interval, from, to;
  for (var i = 0; i < lines.length; i++) {
    if (!_isHeading(lines[i], wanted)) continue;
    // the dose follows the heading after a line or two naming the pests
    var start = i + 1;
    while (start < lines.length &&
        start <= i + 6 &&
        !_doseStart.hasMatch(lines[start])) {
      start++;
    }
    if (start >= lines.length || start > i + 6) continue;
    // the part ends where the next dose or a title in capitals begins
    var end = start + 1;
    while (end < lines.length &&
        end < start + 30 &&
        !_doseStart.hasMatch(lines[end]) &&
        !_capitals.hasMatch(lines[end])) {
      end++;
    }
    final part = lines.sublist(start, end).join(' ');
    final d = _dose.firstMatch(part);
    if (d != null) {
      final value = double.parse(d[1]!.replaceAll(',', '.'));
      final u = '${d[2]!.toLowerCase()}/ha';
      if (maxDose == null || (u == unit && value > maxDose)) {
        maxDose = value;
        unit = u;
      }
    }
    final c = int.tryParse(_count.firstMatch(part)?[1] ?? '');
    if (c != null && (count == null || c < count)) count = c;
    final n = int.tryParse(_interval.firstMatch(part)?[1] ?? '');
    if (n != null && (interval == null || n > interval)) interval = n;
    final w = _water.firstMatch(part);
    if (w != null) {
      final a = int.parse(w[1]!), b = int.parse(w[2] ?? w[1]!);
      if (from == null || a < from) from = a;
      if (to == null || b > to) to = b;
    }
  }
  return LabelLimits(
    maxDose: maxDose,
    doseUnit: unit,
    maxCount: count,
    intervalDays: interval,
    waterFrom: from,
    waterTo: to,
  );
}
