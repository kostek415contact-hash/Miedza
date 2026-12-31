/// What the farm can tell the assistant, without money and without people.
library;

import '../domain/assistant.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import 'farm.dart';

String _date(DateTime d) => formatDate(d);

/// The dates of the next [days] days, and those just missed.
List<String> comingUp(Farm farm, {int days = 30}) {
  final today = farm.today;
  final from = DateTime(today.year, today.month, today.day - 14);
  final to = DateTime(today.year, today.month, today.day + days);
  return [
    for (final d in farm.dueDates)
      if (!d.date.isBefore(from) && !d.date.isAfter(to))
        '${_date(d.date)}: ${t(d.key, d.args)}',
  ];
}

/// What the records lack.
List<String> missing(Farm farm) {
  String numbers(Iterable<Parcel> list) => list.map((p) => p.number).join(', ');
  final crops = [
    for (final c in farm.crops)
      if (c.season == farm.season && c.kind == CropKind.main) c,
  ];
  final empty = farm.parcels.where(
    (p) => !crops.any((c) => c.areaOn(p.id) > 0),
  );
  final unmapped = farm.parcels.where((p) => p.outline.isEmpty);
  final untested = farm.parcels.where(
    (p) => !farm.soilTests.any((x) => x.parcelId == p.id),
  );
  final unsown = [
    for (final c in crops)
      if (c.sownOn == null && !c.ended) c.name,
  ];
  return [
    if (empty.isNotEmpty)
      t('assistant.missing.crop', {
        'season': farm.season,
        'list': numbers(empty),
      }),
    if (unmapped.isNotEmpty)
      t('assistant.missing.outline', {'list': numbers(unmapped)}),
    if (untested.isNotEmpty)
      t('assistant.missing.soil', {'list': numbers(untested)}),
    if (unsown.isNotEmpty)
      t('assistant.missing.sown', {'list': unsown.toSet().join(', ')}),
  ];
}

/// The facts, the most asked about first.
String farmFacts(Farm farm) {
  final parcels = {for (final p in farm.allParcels) p.id: p.number};
  final crops = {for (final c in farm.crops) c.id: c};
  final animals = <String, int>{};
  if (farm.sees('animal')) {
    for (final a in farm.animals) {
      if (a.goneEvent.isNotEmpty) continue;
      final kind = t('species.${a.kind.species.name}');
      animals[kind] = (animals[kind] ?? 0) + 1;
    }
  }
  return trimFacts([
    'Dzisiaj: ${_date(farm.today)}. Sezon: ${farm.season}.',
    'Uprawy w sezonie:',
    for (final c in farm.crops)
      if (c.season == farm.season)
        '- ${c.name}: ${formatHectares(c.area)} ha, działka '
            '${c.parts.map((p) => parcels[p.parcelId] ?? '?').join(', ')}'
            '${c.sownOn == null ? '' : ', siew ${_date(c.sownOn!)}'}'
            '${c.ended ? ', zakończona' : ''}',
    'Terminy:',
    for (final line in comingUp(farm, days: 60)) '- $line',
    'Braki:',
    for (final line in missing(farm)) '- $line',
    if (animals.isNotEmpty)
      'Zwierzęta: ${animals.entries.map((e) => '${e.key} ${e.value}').join(', ')}.',
    'Ostatnie opryski:',
    for (final x
        in (farm.treatments.toList()..sort((a, b) => b.date.compareTo(a.date)))
            .take(10))
      '- ${_date(x.date)} ${crops[x.cropId]?.name ?? ''}: '
          '${x.products.map((p) => p.name).join(', ')}',
    'Działki:',
    for (final p in farm.parcels) '- ${p.number}: ${formatHectares(p.area)} ha',
  ]);
}
