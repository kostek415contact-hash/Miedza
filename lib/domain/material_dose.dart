import 'other_use.dart';
import 'register.dart';

/// Product per so much of the treated material or room, such as 200 ml per
/// 100 kg or 10 g per m².
class DoseRate {
  const DoseRate(this.value, this.unit, this.per, this.base);

  final double value;

  /// One of [quantityUnits].
  final String unit;

  /// How many [base] units the value is for.
  final double per;

  /// 'kg', 'm²' or 'm³'.
  final String base;

  String get label =>
      per == 1 ? '$unit/$base' : '$unit/${formatRate(per)} $base';

  DoseRate withValue(double v) => DoseRate(v, unit, per, base);

  /// The product needed for [size] given in [sizeUnit]; null when the units
  /// do not fit together. Large amounts become litres and kilograms.
  ({double value, String unit})? needed(double size, String sizeUnit) {
    final inBase = switch (sizeUnit) {
      't' when base == 'kg' => size * 1000,
      _ when sizeUnit == base => size,
      _ => null,
    };
    if (inBase == null) return null;
    final v = value * inBase / per;
    if (v >= 1000 && unit == 'ml') return (value: v / 1000, unit: 'l');
    if (v >= 1000 && unit == 'g') return (value: v / 1000, unit: 'kg');
    return (value: v, unit: unit);
  }
}

/// The units offered for a dose typed by hand.
List<DoseRate> standardRates(UseKind kind) => kind == UseKind.seed
    ? const [
        DoseRate(0, 'ml', 100, 'kg'),
        DoseRate(0, 'l', 100, 'kg'),
        DoseRate(0, 'g', 100, 'kg'),
        DoseRate(0, 'ml', 1000, 'kg'),
        DoseRate(0, 'l', 1000, 'kg'),
        DoseRate(0, 'kg', 1000, 'kg'),
      ]
    : const [
        DoseRate(0, 'ml', 1, 'm²'),
        DoseRate(0, 'g', 1, 'm²'),
        DoseRate(0, 'ml', 100, 'm²'),
        DoseRate(0, 'l', 1000, 'm²'),
        DoseRate(0, 'g', 1, 'm³'),
        DoseRate(0, 'g', 500, 'm³'),
        DoseRate(0, 'ml', 1000, 'kg'),
      ];

double _num(String s) =>
    double.parse(s.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));

const _number = r'(\d+(?:[.,]\d+)?)';
const _unit = r'(ml|litr\w*|l|kg|g)';
const _size =
    r'((?:10 000|\d+(?:[.,]\d+)?)\s*)?(kg|ton\w*|t|m2|m²|m3|m³)(?![\wąćęłńóśźż])';

final _doses = [
  RegExp(
    '$_number\\s*$_unit(?:\\s+środka)?\\s*/\\s*$_size',
    caseSensitive: false,
  ),
  RegExp(
    '$_number\\s*$_unit\\s+(?:[^/.]{0,60}?\\s)?na\\s+$_size',
    caseSensitive: false,
  ),
];

/// The dose per weight, area or volume stated in the register text: the
/// maximum one where the text names it.
DoseRate? materialDose(String text) {
  final at = text.toLowerCase().indexOf('maksymalna');
  final part = at < 0 ? text : text.substring(at);
  RegExpMatch? found;
  for (final pattern in _doses) {
    final m = pattern.firstMatch(part);
    if (m != null && (found == null || m.start < found.start)) found = m;
  }
  if (found == null) return null;
  final unit = found[2]!.toLowerCase();
  var per = found[3] == null ? 1.0 : _num(found[3]!);
  var base = found[4]!.toLowerCase();
  if (base.startsWith('t')) {
    base = 'kg';
    per *= 1000;
  }
  return DoseRate(
    _num(found[1]!),
    unit.startsWith('l') ? 'l' : unit,
    per,
    base.replaceAll('2', '²').replaceAll('3', '³'),
  );
}

/// Water to add, in the units of the label: millilitres per the same amount of
/// material as the dose.
({double from, double to})? waterAddition(String text) {
  final m = RegExp(
    r'z dodatkiem[\s–-]*(\d+)(?:\s*[-–]\s*(\d+))?\s*ml wody',
    caseSensitive: false,
  ).firstMatch(text);
  if (m == null) return null;
  final from = double.parse(m[1]!);
  return (from: from, to: m[2] == null ? from : double.parse(m[2]!));
}

final _indoors = RegExp(
  'magazyn|pomieszcz|komor|pieczar|szklarni|osłon|młyn|elewator|ziarno zbóż',
  caseSensitive: false,
);

/// Outdoor places the register also calls storage.
final _outdoors = RegExp(
  'place magazynowe|tereny|podjazd|wokół',
  caseSensitive: false,
);

/// The registered uses that belong to the seed or the enclosed-room records,
/// with their dose.
List<(RegisterUse, DoseRate)> materialUses(
  Iterable<RegisterUse> uses,
  UseKind kind,
) {
  final out = <(RegisterUse, DoseRate)>[];
  for (final u in uses) {
    final about = '${u.crops} ${u.pest} ${u.dose}';
    final indoors = _indoors.hasMatch(about) && !_outdoors.hasMatch(u.crops);
    var dose = materialDose(u.dose);
    if (kind == UseKind.seed) {
      if (dose != null && dose.base == 'kg' && !indoors) out.add((u, dose));
      continue;
    }
    if (!indoors) continue;
    // greenhouses often have doses per hectare
    if (dose == null) {
      final perHa = u.maxDose;
      if (perHa != null) {
        dose = DoseRate(perHa.value, perHa.unit.split('/').first, 10000, 'm²');
      }
    }
    if (dose != null) out.add((u, dose));
  }
  return out;
}
