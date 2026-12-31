/// Crop rotation: the GAEC 7 norm as ARiMR describes it for 2026 (gov.pl,
/// "Warunkowość"), and general agronomic advice for the next crop.
library;

import '../fields/models.dart';
import 'rotation_extras.dart';
import '../fields/soil.dart';

enum CropGroup {
  cereal,
  maize,
  rape,
  beet,
  potato,
  legume,
  grass,
  vegetable,
  fruit,
  other,
}

const _groups = <String, CropGroup>{
  'crops.winter_wheat': CropGroup.cereal,
  'crops.spring_wheat': CropGroup.cereal,
  'crops.winter_barley': CropGroup.cereal,
  'crops.spring_barley': CropGroup.cereal,
  'crops.winter_rye': CropGroup.cereal,
  'crops.winter_triticale': CropGroup.cereal,
  'crops.spring_triticale': CropGroup.cereal,
  'crops.spring_oats': CropGroup.cereal,
  'crops.maize': CropGroup.maize,
  'crops.winter_rape': CropGroup.rape,
  'crops.spring_rape': CropGroup.rape,
  'crops.mustard': CropGroup.rape,
  'crops.cabbage': CropGroup.rape,
  'crops.sugar_beet': CropGroup.beet,
  'crops.fodder_beet': CropGroup.beet,
  'crops.potato': CropGroup.potato,
  'crops.onion': CropGroup.vegetable,
  'crops.carrot': CropGroup.vegetable,
  'crops.alfalfa': CropGroup.legume,
  'crops.clover': CropGroup.legume,
  'crops.lupin': CropGroup.legume,
  'crops.peas': CropGroup.legume,
  'crops.soybean': CropGroup.legume,
  'crops.grass': CropGroup.grass,
  'crops.phacelia': CropGroup.other,
  'crops.apple': CropGroup.fruit,
  'crops.plum': CropGroup.fruit,
  'crops.pear': CropGroup.fruit,
  'crops.cherry': CropGroup.fruit,
  'crops.strawberry': CropGroup.fruit,
};

CropGroup groupOf(String key) => _groups[key] ?? CropGroup.other;

/// Legumes and grasses are left out of the rotation conditions.
bool improvesSoil(CropGroup g) =>
    g == CropGroup.legume || g == CropGroup.grass || g == CropGroup.fruit;

/// Years which should pass before the same group returns; advice, not law.
const defaultBreaks = {
  CropGroup.rape: 3,
  CropGroup.beet: 3,
  CropGroup.potato: 3,
  CropGroup.legume: 3,
  CropGroup.vegetable: 3,
};

/// Crops which want a better soil, and those which cope with a light one.
const _demanding = {
  'crops.winter_wheat',
  'crops.spring_wheat',
  'crops.winter_barley',
  'crops.winter_rape',
  'crops.sugar_beet',
  'crops.onion',
  'crops.soybean',
  'crops.alfalfa',
};
const _modest = {'crops.winter_rye', 'crops.lupin', 'crops.spring_oats'};

/// Harvested too late for the next winter crop to be sown in time.
const _tooLateFor = <String, Set<String>>{
  'crops.winter_rape': {
    'crops.maize',
    'crops.sugar_beet',
    'crops.fodder_beet',
    'crops.potato',
    'crops.soybean',
    'crops.cabbage',
    'crops.carrot',
    'crops.onion',
  },
  'crops.winter_barley': {
    'crops.maize',
    'crops.sugar_beet',
    'crops.fodder_beet',
    'crops.soybean',
    'crops.cabbage',
    'crops.carrot',
  },
};

bool sownTooLate(String key, String? before) =>
    _tooLateFor[key]?.contains(before) ?? false;

enum Advice {
  tooLate,
  lowPh,
  sameCrop,
  tooSoon,
  cerealsAgain,
  fourthYear,
  soilTooLight,
  afterLegume,
  breaksCereals,
  lightSoil,
}

typedef Proposal = ({String key, int score, List<Advice> advice});

/// [wanted] ordered from the best one for a parcel. [history] maps a season to
/// the key of the main crop, or its name when it is not in the catalogue.
List<Proposal> proposals({
  required int season,
  required Map<int, String> history,
  required Iterable<String> wanted,
  SoilCategory? soil,
  Map<CropGroup, int> breaks = defaultBreaks,
  bool acid = false,
}) {
  final last = history[season - 1];
  final lastGroup = last == null ? null : groupOf(last);
  final out = <Proposal>[];
  for (final key in wanted) {
    final group = groupOf(key);
    if (group == CropGroup.fruit) continue;
    final advice = <Advice>[];
    var score = 0;
    void add(Advice a, int points) {
      advice.add(a);
      score += points;
    }

    if (sownTooLate(key, last)) add(Advice.tooLate, -200);
    if (acid && acidShy.contains(key)) add(Advice.lowPh, -30);
    if (!improvesSoil(group) &&
        [1, 2, 3].every((n) => history[season - n] == key)) {
      add(Advice.fourthYear, -100);
    }
    if (last == key && group != CropGroup.grass) {
      add(Advice.sameCrop, -40);
    }
    final gap = breaks[group];
    if (gap != null &&
        last != key &&
        [for (var n = 1; n <= gap; n++) history[season - n]]
            .any((k) => k != null && groupOf(k) == group)) {
      add(Advice.tooSoon, -30);
    }
    if (group == CropGroup.cereal && lastGroup == CropGroup.cereal) {
      if (last != key) add(Advice.cerealsAgain, -10);
    } else if (lastGroup == CropGroup.cereal) {
      add(Advice.breaksCereals, 15);
    }
    if (lastGroup == CropGroup.legume && group != CropGroup.legume) {
      add(Advice.afterLegume, 20);
    }
    final light = soil == SoilCategory.veryLight || soil == SoilCategory.light;
    if (light && _demanding.contains(key)) add(Advice.soilTooLight, -35);
    if (light && _modest.contains(key)) add(Advice.lightSoil, 10);
    out.add((key: key, score: score, advice: advice));
  }
  return out..sort((a, b) => b.score.compareTo(a.score));
}

/// How the main crops of one season stand against GAEC 7.
class Gaec7 {
  const Gaec7({
    required this.arable,
    required this.shares,
    required this.changed,
    required this.fourth,
  });

  /// Arable land with a main crop.
  final Ares arable;

  /// Share of each crop, largest first.
  final List<double> shares;

  /// Share of arable land with another crop than the year before, or with a
  /// crop or catch crop which counts as rotation.
  final double changed;

  /// Parcels where the same crop stands for the fourth year.
  final List<String> fourth;

  /// The norm does not apply to 10 ha of arable land or less.
  bool get applies => arable > 1000;

  bool get rotation => changed >= 0.4 - 1e-9 && fourth.isEmpty;

  bool get diversification {
    if (shares.isEmpty) return false;
    if (shares.first > 0.75 + 1e-9) return false;
    if (arable <= 3000) return shares.length >= 2;
    return shares.length >= 3 && shares[0] + shares[1] <= 0.95 + 1e-9;
  }

  bool get met => !applies || rotation || diversification;
}

/// [crops] of all seasons; [keyOf] turns a crop name into a catalogue key.
Gaec7 gaec7(
  int season,
  List<Crop> crops,
  String Function(String) keyOf, {
  Set<String> Function(String parcel)? lineage,
}) {
  List<Crop> mains(int year) => [
    for (final c in crops)
      if (c.season == year && c.kind == CropKind.main) c,
  ];
  final now = [
    for (final c in mains(season))
      if (groupOf(keyOf(c.name)) != CropGroup.fruit) c,
  ];
  // a parcel made by a split or a merge carries on the past of the old ones
  Set<String> on(int year, String parcel) {
    final ids = lineage?.call(parcel) ?? {parcel};
    return {
      for (final c in mains(year))
        if (ids.any((id) => c.areaOn(id) > 0)) keyOf(c.name),
    };
  }

  final catches = {
    for (final c in crops)
      if (c.season == season && c.kind != CropKind.main)
        for (final p in c.parts) p.parcelId,
  };
  var arable = 0, changed = 0;
  final byCrop = <String, int>{};
  final fourth = <String>{};
  for (final c in now) {
    final key = keyOf(c.name);
    final improving = improvesSoil(groupOf(key));
    for (final part in c.parts) {
      arable += part.area;
      byCrop[key] = (byCrop[key] ?? 0) + part.area;
      final before = on(season - 1, part.parcelId);
      if (improving ||
          catches.contains(part.parcelId) ||
          before.isNotEmpty && !before.contains(key)) {
        changed += part.area;
      }
      if (!improving &&
          !catches.contains(part.parcelId) &&
          [1, 2, 3].every((n) => on(season - n, part.parcelId).contains(key))) {
        fourth.add(part.parcelId);
      }
    }
  }
  final shares = [for (final a in byCrop.values) a / arable]
    ..sort((a, b) => b.compareTo(a));
  return Gaec7(
    arable: arable,
    shares: shares,
    changed: arable == 0 ? 0 : changed / arable,
    fourth: fourth.toList(),
  );
}
