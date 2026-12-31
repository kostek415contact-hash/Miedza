import '../../l10n/strings.dart';
import '../animals/animals.dart';
import '../system/calls.dart';
import '../records/field_work.dart';
import 'schemes.dart';
import '../fields/soil.dart';

/// A date to keep, with the text key that names it and its values.
class Deadline {
  const Deadline(this.date, this.key, [this.args = const {}]);

  final DateTime date;
  final String key;
  final Map<String, Object> args;
}

/// The basic window for the area payment application ends on 15 May, on the
/// next working day when that is a weekend. It is often extended.
DateTime applicationEnd(int year) {
  var d = DateTime(year, 5, 15);
  while (d.weekday > DateTime.friday) {
    d = DateTime(d.year, d.month, d.day + 1);
  }
  return d;
}

/// Everything that follows from what the farm has recorded, oldest first:
/// from [today] back 60 days and ahead 13 months. [parcels] maps ids to
/// numbers.
List<Deadline> deadlines({
  required DateTime today,
  required Map<String, String> parcels,
  required List<Declaration> declarations,
  required List<Certificate> certificates,
  required List<SoilTest> soilTests,
  required List<Fertilisation> fertilisations,
  List<Call> calls = const [],
  List<AnimalEvent> animals = const [],
  List<({String parcel, int season, DateTime date})> harvests = const [],
}) {
  final out = <Deadline>[];
  void add(DateTime date, String key, [Map<String, Object> args = const {}]) =>
      out.add(Deadline(date, key, args));

  // ARiMR's own date replaces the rule, so an extension is followed
  final published = <int, DateTime>{};
  for (final c in calls.where((c) => c.areaPayment)) {
    final old = published[c.closes.year];
    if (old == null || c.closes.isAfter(old)) {
      published[c.closes.year] = c.closes;
    }
  }
  for (final year in [today.year, today.year + 1]) {
    add(DateTime(year, 3, 15), 'due.application_start', {'year': year});
    add(published[year] ?? applicationEnd(year), 'due.application_end', {
      'year': year,
    });
  }
  for (final c in calls.where((c) => c.forFarms && !c.areaPayment)) {
    final args = {'name': '${c.code} ${c.name}'.trim()};
    if (c.opens.isAfter(today)) add(c.opens, 'due.call_start', args);
    add(c.closes, 'due.call_end', args);
  }

  // the numbers of the parcels declared for a scheme, per season
  final declared = <(int, EcoScheme), List<String>>{};
  for (final d in declarations) {
    final number = parcels[d.parcelId];
    if (number == null) continue;
    for (final s in d.schemes) {
      (declared[(d.season, s)] ??= []).add(number);
    }
  }
  for (final MapEntry(key: (year, scheme), value: numbers)
      in declared.entries) {
    final args = {'parcels': (numbers..sort()).join(', ')};
    void due(int y, int month, int day, String key) =>
        add(DateTime(y, month, day), key, args);
    final end = applicationEnd(year);
    switch (scheme) {
      case EcoScheme.extensiveGrass:
        due(year, 4, 1, 'due.grass_start');
        due(year, 9, 30, 'due.grass_end');
      case EcoScheme.catchCrop:
        // the window opens, closes, then what may be done and from when
        due(year, 7, 1, 'due.catch_open');
        due(year, 10, 1, 'due.catch_sow');
        due(year, 11, 16, 'due.catch_mulch');
        due(year + 1, 2, 15, 'due.catch_keep');
        due(year + 1, 2, 16, 'due.catch_free');
      case EcoScheme.nutrientPlan || EcoScheme.nutrientPlanLime:
        // as in 2026: by the end of late applications, winter crops later
        add(DateTime(end.year, end.month, end.day + 25), 'due.plan', args);
        due(year, 9, 30, 'due.plan_winter');
      case EcoScheme.pollinators:
        due(year, 8, 31, 'due.pollinators');
        due(year, 9, 1, 'due.pollinators_free');
      case EcoScheme.certifiedSeed:
        // the invoice or the release note, 25 days after the application ends
        add(
          DateTime(year, end.month, end.day + 25),
          'due.seed_documents',
          args,
        );
      case EcoScheme.biological:
        due(year, 9, 15, 'due.biological');
      case EcoScheme.waterRetention:
        due(year, 5, 1, 'due.water_start');
        due(year, 9, 30, 'due.water_end');
      case EcoScheme.fallow:
        due(year, 7, 31, 'due.fallow');
        due(year, 10, 31, 'due.fallow_weeds');
      case EcoScheme.cropStructure ||
          EcoScheme.manure12h ||
          EcoScheme.slurryApplied ||
          EcoScheme.simplifiedTillage ||
          EcoScheme.straw ||
          EcoScheme.integratedProduction:
        break;
    }
  }

  // the straw of a harvested crop has to go into the soil and be written down
  for (final h in harvests) {
    final wanted = declared[(h.season, EcoScheme.straw)] ?? const [];
    if (wanted.contains(h.parcel)) {
      add(h.date, 'due.straw', {'parcels': h.parcel});
    }
  }

  // a geotagged photo or a declaration within 14 days of spreading manure
  for (final f in fertilisations) {
    final scheme = switch (f.type) {
      FertiliserType.naturalSolid => EcoScheme.manure12h,
      FertiliserType.naturalLiquid => EcoScheme.slurryApplied,
      _ => null,
    };
    if (scheme == null) continue;
    final wanted = declared[(f.date.year, scheme)] ?? const [];
    final numbers = f.parcels.split(RegExp(r'[,;] *'));
    if (!numbers.any(wanted.contains)) continue;
    add(
      DateTime(f.date.year, f.date.month, f.date.day + 14),
      'due.manure_photo',
      {'parcels': f.parcels},
    );
  }

  for (final c in certificates) {
    add(c.due, 'due.${c.kind.name}', {'name': c.name});
  }

  final latest = <String, DateTime>{};
  for (final s in soilTests) {
    final old = latest[s.parcelId];
    if (old == null || s.date.isAfter(old)) latest[s.parcelId] = s.date;
  }
  for (final MapEntry(key: id, value: date) in latest.entries) {
    final number = parcels[id];
    if (number == null) continue;
    add(DateTime(date.year + 4, date.month, date.day), 'due.soil', {
      'parcels': number,
    });
  }

  for (final year in [today.year, today.year + 1]) {
    for (final day in censusDue(animals, year)) {
      add(day, 'due.census');
    }
  }

  final from = DateTime(today.year, today.month, today.day - 60);
  final to = DateTime(today.year, today.month + 13, today.day);
  return [
    ...out.where((d) => !d.date.isBefore(from) && d.date.isBefore(to)),
    // an unsent report stays however late it is
    for (final e in animals)
      if (e.reported == null && e.reportBy != null)
        Deadline(e.reportBy!, 'due.report', {
          'name': e.species == Species.cattle
              ? e.tag
              : '${t('animal.${e.species.name}')}, '
                    '${t('animal.heads', {'count': e.count})}',
        }),
  ]..sort((a, b) => a.date.compareTo(b.date));
}
