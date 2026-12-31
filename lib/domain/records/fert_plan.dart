import '../fields/soil.dart';

/// Nutrients planned for one crop, kg/ha.
class FertPlan {
  const FertPlan({this.n = '', this.p2o5 = '', this.k2o = ''});

  factory FertPlan.fromJson(Map<String, Object?> j) => FertPlan(
    n: j['n'] as String? ?? '',
    p2o5: j['p2o5'] as String? ?? '',
    k2o: j['k2o'] as String? ?? '',
  );

  final String n, p2o5, k2o;

  Map<String, Object?> toJson() => {'n': n, 'p2o5': p2o5, 'k2o': k2o};
}

/// Highest total nitrogen from all sources in kg/ha, table 14 of the action
/// programme (Journal of Laws 2023, item 244). Keys of the crop catalogue;
/// spring barley as fodder barley, rye as population rye.
const _maxNitrogen = <String, double>{
  'crops.winter_wheat': 200,
  'crops.spring_wheat': 160,
  'crops.winter_barley': 140,
  'crops.spring_barley': 140,
  'crops.winter_rye': 120,
  'crops.winter_triticale': 180,
  'crops.spring_triticale': 180,
  'crops.spring_oats': 120,
  'crops.maize': 240,
  'crops.winter_rape': 240,
  'crops.spring_rape': 240,
  'crops.sugar_beet': 180,
  'crops.fodder_beet': 200,
  'crops.potato': 180,
  'crops.onion': 200,
  'crops.carrot': 200,
  'crops.apple': 100,
  'crops.plum': 100,
  'crops.pear': 100,
  'crops.cherry': 100,
  'crops.strawberry': 60,
  'crops.cabbage': 300,
  'crops.mustard': 120,
  'crops.phacelia': 100,
};

/// Legumes, where the limit is given for mineral fertiliser.
const legumes = {
  'crops.alfalfa',
  'crops.clover',
  'crops.lupin',
  'crops.peas',
  'crops.soybean',
};

/// The limit for a crop of the catalogue, lowered on light soils; null when
/// the table has no single value for it.
double? maxNitrogen(String cropKey, [SoilCategory? soil]) {
  final base = legumes.contains(cropKey) ? 30.0 : _maxNitrogen[cropKey];
  if (base == null) return null;
  return switch (soil) {
    SoilCategory.veryLight => base * 80 / 100,
    SoilCategory.light => base * 90 / 100,
    _ => base,
  };
}
