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
  return [
    if (when != null) _remark(context, t('rotation.crowded.${when.name}')),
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
