import '../fields/models.dart';
import 'treatment.dart';

/// Treatments dated from [from] to [to], both included, oldest first.
List<Treatment> inRange(Iterable<Treatment> all, DateTime from, DateTime to) =>
    [
      for (final t in all)
        if (!t.date.isBefore(from) && !t.date.isAfter(to)) t,
    ]..sort((a, b) => a.date.compareTo(b.date));

/// One CSV cell. Text starting like a formula is kept as text.
String csvCell(String value) {
  final safe = value.startsWith(RegExp(r'[=+\-@\t\r]')) ? "'$value" : value;
  return safe.contains(RegExp('[;"\r\n]'))
      ? '"${safe.replaceAll('"', '""')}"'
      : safe;
}

/// A line for every product of every treatment, separated by semicolons, with a
/// byte order mark so that spreadsheets read Polish letters.
String treatmentsCsv(
  List<Treatment> treatments,
  List<String> header, [
  String Function(Treatment)? location,
]) {
  final lines = [
    header,
    for (final t in treatments)
      for (final p in t.products)
        [
          t.date.toIso8601String().substring(0, 10),
          t.time,
          t.parcels,
          t.plotLabel,
          t.cropName,
          t.eppo,
          t.bbch,
          formatHectares(t.area),
          p.name,
          p.permitNo,
          p.dose,
          p.unit,
          t.reason,
          t.temperature,
          t.wind,
          t.weatherSource,
          if (location != null) location(t),
        ],
  ];
  return '\uFEFF${lines.map((l) => '${l.map(csvCell).join(';')}\r\n').join()}';
}
