import '../fields/models.dart';

/// A number with a comma and at most two decimals.
String formatNumber(double value) => value
    .toStringAsFixed(2)
    .replaceFirst(RegExp(r'\.?0+$'), '')
    .replaceAll('.', ',');

/// How much of a product [area] needs at [dose] in [unit] (such as "l/ha").
/// Large amounts of grams and millilitres become kilograms and litres.
({double value, String unit}) productAmount(
  double dose,
  String unit,
  Ares area,
) {
  final value = dose * area / 100;
  final base = unit.split('/').first;
  if (value >= 1000 && base == 'g') return (value: value / 1000, unit: 'kg');
  if (value >= 1000 && base == 'ml') return (value: value / 1000, unit: 'l');
  return (value: value, unit: base);
}

/// Splits [liquid] litres of spray into fillings of a [tank].
({int full, double rest}) tankFills(double liquid, double tank) {
  // tolerate rounding, so that 1000 l in a 1000 l tank is one filling
  final full = ((liquid + 0.001) / tank).floor();
  final rest = liquid - full * tank;
  return (full: full, rest: rest < 0.01 ? 0 : rest);
}
