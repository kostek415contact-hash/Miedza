part of 'rotation_page.dart';

/// The three ways of choosing crops.
enum Variant { habit, profit, soil }

/// Money of a crop entered by the farmer, per hectare.
double? _profitOf(Farm farm, String key) {
  final r = farm.rotationRule('crop:$key');
  final y = r['yield'] as num?, price = r['price'] as num?;
  if (y == null || price == null) return null;
  final extra = ((r['subsidy'] as num?) ?? 0) - ((r['cost'] as num?) ?? 0);
  return (y * price + extra).toDouble();
}

Map<String, Object?> _parcelRule(Farm farm, String id) =>
    farm.rotationRule('parcel:$id');

Set<Disease> _diseasesOn(Farm farm, String id) => {
  for (final d in _parcelRule(farm, id)['diseases'] as List? ?? const [])
    Disease.values.byName('$d'),
};

bool _acid(Farm farm, String id) {
  final ids = farm.lineage(id);
  final test = farm.soilTests
      .where((x) => ids.contains(x.parcelId))
      .firstOrNull;
  final ph = double.tryParse(test?.ph.replaceAll(',', '.') ?? '');
  if (test == null || ph == null) return false;
  return const {
    LimeNeed.necessary,
    LimeNeed.needed,
  }.contains(limeNeed(ph, test.category));
}

Set<Machine> _missing(Farm farm) => {
  for (final m in farm.rotationRule('farm')['missing'] as List? ?? const [])
    Machine.values.byName('$m'),
};

/// Crops which can be proposed at all on this farm.
Set<String> _planCrops(Farm farm) {
  final wanted = {
    ..._wantedOn(farm),
    for (final e in farm.rotationLimits.entries)
      if (e.value.min != null) e.key,
  };
  for (final m in _missing(farm)) {
    wanted.removeAll(machineCrops[m]!);
  }
  return wanted;
}

typedef PlannedField = ({Parcel parcel, String key, Ares area});

/// The plan of one variant for all parcels.
Map<int, List<PlannedField>> _planOf(Farm farm, Variant variant) {
  final season = farm.season;
  final parcels = farm.parcels;
  final fields = farm.rotationFields;
  final pins = farm.rotationPins;
  final wanted = _planCrops(farm);
  final breaks = _breaksOn(farm);
  final best = [for (final k in wanted) (_profitOf(farm, k) ?? 0).abs()]
      .fold(0.0, (a, b) => b > a ? b : a);
  final data = [
    for (final p in parcels)
      (
        id: p.id,
        area: p.area,
        history: _historyOf(farm, p.id),
        soil: _soilOf(farm, p.id),
      ),
  ];
  int? until(String id) => _parcelRule(farm, id)['until'] as int?;
  final plan = planGrouped(
    groups: {
      for (final p in parcels)
        p.id: '${_parcelRule(farm, p.id)['group'] ?? ''}',
    },
    parcels: data,
    plan: (merged, standsFor) {
      // a rule of any parcel of a group holds for the whole group
      Iterable<String> members(String head) =>
          standsFor.entries.where((e) => e.value == head).map((e) => e.key);
      return planRotation(
        season: season,
        years: farm.rotationYears,
        parcels: merged,
        wanted: wanted,
        breaks: breaks,
        sequence: farm.rotationSequence,
        limits: farm.rotationLimits,
        fixed: {
          for (final p in merged)
            if (members(p.id).any((id) => fields[id]?.fixed ?? false)) p.id,
        },
        banned: {
          for (final p in merged)
            p.id: {for (final id in members(p.id)) ...?fields[id]?.banned},
        },
        pins: {
          for (final y in pins.entries)
            y.key: {
              for (final e in y.value.entries)
                standsFor[e.key] ?? e.key: e.value,
            },
        },
        acid: {
          for (final p in merged)
            if (members(p.id).any((id) => _acid(farm, id))) p.id,
        },
        ownBreaks: {
          for (final p in merged)
            p.id: breaksFor(breaks, [
              for (final id in members(p.id)) ..._diseasesOn(farm, id),
            ]),
        },
        prefer: switch (variant) {
          Variant.habit => null,
          Variant.profit => (
            k,
          ) => best == 0 ? 0 : 60 * (_profitOf(farm, k) ?? 0) / best,
          Variant.soil => (k) => 25 * humusOf(k),
        },
      );
    },
  );
  final splits = farm.rotationSplits;
  return {
    for (final y in plan.entries)
      y.key: [
        for (final p in parcels)
          if (y.value[p.id] case final key?)
            // a lease which has ended is not planned
            if ((until(p.id) ?? y.key) >= y.key)
              for (final part
                  in (splits[y.key]?[p.id] ?? {key: p.area}).entries)
                (parcel: p, key: part.key, area: part.value),
      ],
  };
}
