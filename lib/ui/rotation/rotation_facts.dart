part of 'rotation_page.dart';

/// What follows from the crops set for the season: the hectares of each, what
/// is left, the seed and nutrients to buy.
List<Widget> _facts(BuildContext context, Farm farm) {
  final theme = Theme.of(context);
  final season = farm.season;
  final fields = <(Parcel, String, Ares)>[
    for (final p in farm.parcels)
      for (final e in _cropAreas(farm, p.id, season).entries)
        (p, e.key, e.value),
  ];
  if (fields.isEmpty) return const [];
  final sums = <String, Ares>{};
  for (final (_, key, area) in fields) {
    sums[key] = (sums[key] ?? 0) + area;
  }
  final free =
      farm.parcels.fold<Ares>(0, (sum, p) => sum + p.usable) -
      sums.values.fold<Ares>(0, (a, b) => a + b);
  final seed = <String, double>{};
  var n = 0.0, p = 0.0, k = 0.0, humus = 0.0, withYield = 0;
  for (final (parcel, key, area) in fields) {
    final r = farm.rotationRule('crop:$key');
    final rate = (r['seed'] as num?)?.toDouble() ?? seedRates[key];
    if (rate != null) seed[key] = (seed[key] ?? 0) + rate * area / 100;
    humus += humusOf(key) * area / 100;
    final y = r['yield'] as num?;
    if (y != null) {
      final need = needs(key, area, y.toDouble(), _soilOf(farm, parcel.id));
      n += need.$1;
      p += need.$2;
      k += need.$3;
      withYield++;
    }
  }
  final when = crowded([for (final (_, key, area) in fields) (key, area)]);
  final acid = [
    for (final parcel in farm.parcels)
      if (_acid(farm, parcel.id)) parcel.number,
  ];
  final home = farm.rotationRule('home');
  final joined = mergeable([
    for (final (parcel, key, _) in fields)
      (parcel: parcel.number, crop: key, rings: parseOutline(parcel.outline)),
  ]);
  final far = home['lat'] is num
      ? farHeavy(
          [
            for (final (parcel, key, area) in fields)
              (
                parcel: parcel.number,
                crop: key,
                area: area,
                at: centreOf(parseOutline(parcel.outline)),
              ),
          ],
          (
            lat: (home['lat']! as num).toDouble(),
            lon: (home['lon']! as num).toDouble(),
          ),
        )
      : const <(String, String, int)>[];
  return [
    if (when != null) _remark(context, t('rotation.crowded.${when.name}')),
    for (final (key, a, b) in joined)
      _remark(
        context,
        t('organise.merge', {'crop': _nameOf(key), 'a': a, 'b': b}),
      ),
    for (final (number, key, metres) in far)
      _remark(
        context,
        t('organise.far', {
          'crop': _nameOf(key),
          'number': number,
          'km': (metres / 1000).toStringAsFixed(1).replaceAll('.', ','),
        }),
      ),
    Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t('season', {'year': season}),
              style: theme.textTheme.titleMedium,
            ),
            for (final e in sums.entries)
              Text('${_nameOf(e.key)}: ${formatHectares(e.value)} ha'),
            if (free > 0)
              Text(t('rotation.split.left', {'area': formatHectares(free)})),
            const SizedBox(height: 8),
            if (seed.isNotEmpty)
              Text(
                t('rotation.seed', {
                  'list': seed.entries
                      .map((e) => '${_nameOf(e.key)} ${e.value.round()} kg')
                      .join(', '),
                }),
              ),
            Text(
              withYield == fields.length
                  ? t('rotation.npk', {
                      'n': n.round(),
                      'p': p.round(),
                      'k': k.round(),
                    })
                  : t('rotation.npk.no_yield'),
            ),
            Text(t('rotation.humus', {'value': humus.toStringAsFixed(1)})),
            if (acid.isNotEmpty)
              Text(t('rotation.lime', {'numbers': acid.join(', ')})),
            Text(t('rotation.rough'), style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    ),
  ];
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

const _rootCrops = {
  'crops.potato',
  'crops.sugar_beet',
  'crops.fodder_beet',
  'crops.carrot',
  'crops.onion',
};

/// Crops which leave the ground bare between wide rows.
const _rowCrops = {..._rootCrops, 'crops.maize'};

/// What the rotation and the ground say about a crop on a parcel; nothing is
/// changed by it. [soil] is the value of the ground under it, when known.
List<String> cropHints(
  Farm farm,
  Parcel parcel,
  String key,
  int season, {
  double? soil,
  Rings? shape,
}) {
  final advice =
      proposals(
        season: season,
        history: _historyOf(farm, parcel.id),
        wanted: [key],
        soil: _soilOf(farm, parcel.id),
        breaks: breaksFor(_breaksOn(farm), _diseasesOn(farm, parcel.id)),
        acid: _acid(farm, parcel.id),
      ).firstOrNull?.advice ??
      const [];
  final herbicides = {
    for (final x in farm.treatments)
      if (x.date.year == season - 1 &&
          farm.crops.any((c) => c.id == x.cropId && c.areaOn(parcel.id) > 0))
        for (final product in x.products)
          if (register
                  .byName(product.name)
                  ?.type
                  .toLowerCase()
                  .contains('herbicyd') ??
              false)
            product.name,
  };
  final saved = farm.store.local('slope_${parcel.id}');
  final steepest = saved.isEmpty
      ? null
      : (jsonDecode(saved) as Map)['max'] as num?;
  final wide = shape == null ? null : typicalWidth(shape);
  final machine = [
    farm.seederWidth ?? 0,
    farm.sprayerWidth ?? 0,
    if (_combined(key)) farm.headerWidth ?? 0,
  ].reduce((a, b) => a > b ? a : b);
  final declared = {
    for (final d in farm.declarations)
      if (d.season == season && d.parcelId == parcel.id) ...d.schemes,
  };
  return [
    if (farm.bannedOn(parcel.id).contains(key)) t('rotation.hint.banned'),
    for (final a in advice) t('rotation.advice.${a.name}'),
    // only where the classes of the ground are known
    if (soil != null &&
        parcel.classMap.isNotEmpty &&
        soilNeed(key) - soil >= 1.5)
      t('rotation.hint.ground'),
    if (herbicides.isNotEmpty)
      t('rotation.hint.herbicide', {'list': herbicides.join(', ')}),
    if (steepest != null && steepest >= 10)
      t('outside.slope_hint', {'max': steepest.round()}),
    if (parcel.water == NearWater.near)
      t('organise.water.near', {
        'm': parcel.slope ? 10 : 5,
        'slurry': parcel.slope ? 15 : 10,
      }),
    if (parcel.water == NearWater.large)
      t('organise.water.large', {'m': parcel.slope ? 25 : 20}),
    if ((parcel.slope || (steepest ?? 0) >= 10) && _rowCrops.contains(key))
      t('organise.erosion'),
    for (final kind in {
      for (final s in farm.spots)
        if (s.parcelId == parcel.id) s.kind,
    })
      if (kind == 'shade' ||
          (kind == 'wet' || kind == 'stone') && _rootCrops.contains(key))
        t('organise.spot.$kind'),
    if (wide != null && machine > 0 && wide < machine)
      t('draw.hint.narrow', {
        'width': wide.round(),
        'machine': formatAmount(machine),
      }),
    if (declared.isNotEmpty)
      t('draw.hint.schemes', {
        'list': declared.map((s) => t('scheme.${s.name}')).join(', '),
      }),
  ];
}

/// The hints for one crop, warnings marked with a sign.
class CropHints extends StatelessWidget {
  const CropHints({
    super.key,
    required this.farm,
    required this.parcel,
    required this.crop,
    required this.season,
    this.piece,
    this.shape,
    this.named = false,
  });

  final Farm farm;
  final Parcel parcel;
  final String crop;
  final int season;
  final PlanPiece? piece;
  final Rings? shape;

  /// Whether the number of the parcel is said first.
  final bool named;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hints = cropHints(
      farm,
      parcel,
      crop,
      season,
      soil: piece?.soil,
      shape: piece?.shape ?? shape,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (named) Text(t('parcel.title', {'number': parcel.number})),
        if (hints.isEmpty)
          Text(t('rotation.hint.good'), style: theme.textTheme.bodySmall)
        else
          for (final hint in hints)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 16,
                  color: theme.colorScheme.tertiary,
                ),
                const SizedBox(width: 6),
                Expanded(child: Text(hint, style: theme.textTheme.bodySmall)),
              ],
            ),
      ],
    );
  }
}
