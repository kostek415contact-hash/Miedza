/// Milk, weights and the withdrawal periods of animals.
library;

import '../../domain/office/business.dart';
import '../../domain/animals/herd.dart';
import '../../domain/records/preset.dart';
import 'farm.dart';
import 'store.dart';

/// One milking total of a day in litres (`milk`) or a weighing in kilograms
/// (`weigh`).
typedef AnimalReading = ({
  String id,
  String animal,
  DateTime date,
  double value,
});

extension Husbandry on Farm {
  List<AnimalReading> readings(String form) => [
    for (final p in presets(form))
      (
        id: p.id,
        animal: p.data['animal'] as String,
        date: DateTime.parse(p.data['date'] as String),
        value: (p.data['value'] as num).toDouble(),
      ),
  ]..sort((a, b) => a.date.compareTo(b.date));

  void saveReading(String form, String animal, DateTime date, double value) {
    final day = date.toIso8601String().substring(0, 10);
    // one entry a day: typing it again corrects it
    final old = readings(form)
        .where((r) => r.animal == animal && r.date == DateTime.parse(day))
        .firstOrNull;
    savePreset(
      Preset(
        id: old?.id ?? Store.newId(),
        form: form,
        name: '$animal $day',
        data: {'animal': animal, 'date': day, 'value': value},
      ),
    );
  }

  /// The last day on which the meat or the milk of [animal] is still not for
  /// sale, when that day has not passed by [on].
  DateTime? withdrawalUntil(String animal, DateTime on, {bool milk = false}) {
    final days = [
      for (final x in treatings)
        if (x.animal == animal)
          if (milk ? x.milkUntil : x.meatUntil case final d?
              when !d.isBefore(on))
            d,
    ]..sort();
    return days.lastOrNull;
  }

  /// What one [unit] of [name] cost the last time it was bought.
  ({double price, DateTime date})? lastPrice(String name, String unit) {
    final wanted = name.trim().toLowerCase();
    ({double price, DateTime date})? found;
    for (final p in papers) {
      if (p.sale || p.kind == PaperKind.count) continue;
      if (found != null && p.date.isBefore(found.date)) continue;
      for (final l in p.lines) {
        if (l.name.trim().toLowerCase() == wanted &&
            l.unit == unit &&
            l.quantity > 0 &&
            l.value > 0) {
          found = (price: l.value / l.quantity, date: p.date);
        }
      }
    }
    return found;
  }

  /// The animal of an ear tag which is still here.
  Animal? animalByTag(String tag) => animals
      .where((a) => a.goneEvent.isEmpty && a.tag.isNotEmpty && a.tag == tag)
      .firstOrNull;
}

/// Average litres of a day over the thirty days up to [today].
double? averageMilk(Iterable<AnimalReading> of, DateTime today) {
  final from = DateTime(today.year, today.month, today.day - 30);
  final recent = [
    for (final r in of)
      if (r.date.isAfter(from)) r.value,
  ];
  return recent.isEmpty ? null : recent.reduce((a, b) => a + b) / recent.length;
}

/// Kilograms gained a day between the first and the last weighing, sorted by
/// date.
double? dailyGain(List<AnimalReading> of) {
  if (of.length < 2) return null;
  final days =
      DateTime.utc(of.last.date.year, of.last.date.month, of.last.date.day)
          .difference(
            DateTime.utc(
              of.first.date.year,
              of.first.date.month,
              of.first.date.day,
            ),
          )
          .inDays;
  return days <= 0 ? null : (of.last.value - of.first.value) / days;
}
