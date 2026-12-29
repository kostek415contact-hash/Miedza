/// What goes along with a rotation plan. Every number here is a rough
/// agronomic value to plan with, not a norm of law.
library;

import 'fert_plan.dart';
import 'models.dart';
import 'rotation.dart';
import 'soil.dart';

/// Crops which suffer most on acid soil.
const acidShy = {
  'crops.sugar_beet',
  'crops.fodder_beet',
  'crops.winter_rape',
  'crops.spring_rape',
  'crops.alfalfa',
  'crops.winter_barley',
  'crops.spring_barley',
  'crops.peas',
  'crops.soybean',
};

enum Disease { clubroot, beetNematode, potatoNematode, sclerotinia }

/// Longer breaks on a parcel where a disease was found.
Map<CropGroup, int> breaksFor(
  Map<CropGroup, int> usual,
  Iterable<Disease> found,
) {
  final out = {...usual};
  void atLeast(CropGroup g, int years) {
    if ((out[g] ?? 0) < years) out[g] = years;
  }

  for (final d in found) {
    switch (d) {
      case Disease.clubroot:
        atLeast(CropGroup.rape, 6);
      case Disease.beetNematode:
        atLeast(CropGroup.beet, 5);
      case Disease.potatoNematode:
        atLeast(CropGroup.potato, 5);
      case Disease.sclerotinia:
        atLeast(CropGroup.rape, 4);
        atLeast(CropGroup.legume, 4);
    }
  }
  return out;
}

enum Machine { beet, potato, forage, vegetable }

const machineCrops = {
  Machine.beet: {'crops.sugar_beet', 'crops.fodder_beet'},
  Machine.potato: {'crops.potato'},
  Machine.forage: {'crops.maize'},
  Machine.vegetable: {'crops.onion', 'crops.carrot', 'crops.cabbage'},
};

const _early = {
  'crops.winter_barley',
  'crops.winter_rape',
  'crops.winter_wheat',
  'crops.winter_rye',
  'crops.winter_triticale',
  'crops.peas',
};

/// Whether a catch crop fits between [crop] and [next]: an early harvest and
/// a spring sowing after it.
bool catchCropFits(String? crop, String? next) =>
    _early.contains(crop) &&
    next != null &&
    !next.contains('winter_') &&
    !{'crops.grass', 'crops.alfalfa', 'crops.clover'}.contains(next);

enum Harvest { july, august, autumn }

Harvest? harvestOf(String key) => switch (key) {
  'crops.winter_barley' || 'crops.winter_rape' || 'crops.peas' => Harvest.july,
  'crops.maize' ||
  'crops.sugar_beet' ||
  'crops.fodder_beet' ||
  'crops.potato' ||
  'crops.soybean' ||
  'crops.carrot' ||
  'crops.cabbage' ||
  'crops.onion' => Harvest.autumn,
  _ => switch (groupOf(key)) {
    CropGroup.cereal || CropGroup.rape || CropGroup.legume => Harvest.august,
    _ => null,
  },
};

/// The time when more than 70% of the planned area is harvested at once.
Harvest? crowded(Iterable<(String, Ares)> fields) {
  if (fields.length < 3) return null;
  final areas = <Harvest, int>{};
  var total = 0;
  for (final (key, area) in fields) {
    total += area;
    final when = harvestOf(key);
    if (when != null) areas[when] = (areas[when] ?? 0) + area;
  }
  return areas.entries.where((e) => e.value > total * 0.7).firstOrNull?.key;
}

/// Change of organic matter in the soil in t/ha, after the Eich and Kundler
/// coefficients rounded to groups of crops.
double humusOf(String key) => switch (groupOf(key)) {
  CropGroup.beet || CropGroup.potato || CropGroup.vegetable => -1.4,
  CropGroup.maize => -1.15,
  CropGroup.cereal || CropGroup.rape => -0.53,
  CropGroup.legume => 0.35,
  CropGroup.grass => 1.05,
  CropGroup.fruit || CropGroup.other => 0,
};

/// Usual sowing rates in kg/ha.
const seedRates = <String, double>{
  'crops.winter_wheat': 200,
  'crops.spring_wheat': 220,
  'crops.winter_barley': 160,
  'crops.spring_barley': 170,
  'crops.winter_rye': 120,
  'crops.winter_triticale': 200,
  'crops.spring_triticale': 210,
  'crops.spring_oats': 160,
  'crops.maize': 25,
  'crops.winter_rape': 3,
  'crops.spring_rape': 4,
  'crops.sugar_beet': 3,
  'crops.fodder_beet': 10,
  'crops.potato': 2500,
  'crops.onion': 4,
  'crops.carrot': 3,
  'crops.grass': 35,
  'crops.alfalfa': 20,
  'crops.clover': 15,
  'crops.mustard': 20,
  'crops.phacelia': 10,
  'crops.lupin': 180,
  'crops.peas': 250,
  'crops.soybean': 130,
  'crops.cabbage': 0.4,
};

/// N, P2O5 and K2O taken up per tonne of yield, kg.
(double, double, double) uptake(String key) => switch (groupOf(key)) {
  CropGroup.cereal || CropGroup.maize => (25, 11, 22),
  CropGroup.rape => (55, 25, 50),
  CropGroup.beet => (4, 1.6, 6),
  CropGroup.potato => (4.5, 1.5, 7),
  CropGroup.legume => (0, 17, 35),
  CropGroup.vegetable => (3, 1.2, 4),
  CropGroup.grass => (18, 6, 22),
  CropGroup.fruit || CropGroup.other => (0, 0, 0),
};

/// N, P2O5 and K2O in kg for a field, never more N than the legal limit.
(double, double, double) needs(
  String key,
  Ares area,
  double yieldPerHa, [
  SoilCategory? soil,
]) {
  final (n, p, k) = uptake(key);
  final ha = area / 100;
  final most = maxNitrogen(key, soil) ?? double.infinity;
  final perHa = n * yieldPerHa;
  return (
    (perHa > most ? most : perHa) * ha,
    p * yieldPerHa * ha,
    k * yieldPerHa * ha,
  );
}

/// Manure at [rate] t/ha to the crops which pay best for it, until the
/// [tonnes] run out. Index of the field and the tonnes for it.
Map<int, double> manureOrder(
  List<(String, Ares)> fields,
  double tonnes, {
  double rate = 30,
}) {
  const order = [
    CropGroup.potato,
    CropGroup.beet,
    CropGroup.vegetable,
    CropGroup.maize,
    CropGroup.rape,
  ];
  final wanted =
      [
        for (final (i, f) in fields.indexed)
          if (order.contains(groupOf(f.$1))) (i, f),
      ]..sort(
        (a, b) => order
            .indexOf(groupOf(a.$2.$1))
            .compareTo(order.indexOf(groupOf(b.$2.$1))),
      );
  final out = <int, double>{};
  var left = tonnes;
  for (final (i, f) in wanted) {
    if (left <= 0) break;
    final give = f.$2 / 100 * rate;
    out[i] = give < left ? give : left;
    left -= give;
  }
  return out;
}
