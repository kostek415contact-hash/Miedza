/// Crop rotation: the GAEC 7 norm as ARiMR describes it for 2026 (gov.pl,
/// "Warunkowość"), and general agronomic advice for the next crop.
library;

import 'models.dart';
import 'rotation_extras.dart';
import 'soil.dart';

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

/// The share of every crop in the three seasons before [season].
Map<String, double> habitualShares(
  int season,
  Iterable<({Ares area, Map<int, String> history})> parcels,
) {
  final areas = <String, int>{};
  var total = 0;
  for (final p in parcels) {
    for (var year = season - 3; year < season; year++) {
      final key = p.history[year];
      if (key == null || groupOf(key) == CropGroup.fruit) continue;
      areas[key] = (areas[key] ?? 0) + p.area;
      total += p.area;
    }
  }
  return {for (final e in areas.entries) e.key: e.value / total};
}

/// Orchards stay, and so does grass kept for two seasons or more.
bool stays(int year, Map<int, String> history) {
  final last = history[year - 1];
  if (last == null) return false;
  return groupOf(last) == CropGroup.fruit ||
      groupOf(last) == CropGroup.grass &&
          history[year - 2] != null &&
          groupOf(history[year - 2]!) == CropGroup.grass;
}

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

typedef PlanParcel = ({
  String id,
  Ares area,
  Map<int, String> history,
  SoilCategory? soil,
});

/// Crops for [years] seasons from [season]: season, parcel id, crop key.
/// Seasons already filled are kept and left out. With a [sequence] every
/// parcel follows it; otherwise the best proposal is taken, keeping every crop
/// close to the share the farm has grown it on until now.
Map<int, Map<String, String>> planRotation({
  required int season,
  required int years,
  required List<PlanParcel> parcels,
  required Iterable<String> wanted,
  Map<CropGroup, int> breaks = defaultBreaks,
  List<String> sequence = const [],
  Map<String, ({Ares? min, Ares? max})> limits = const {},
  Set<String> fixed = const {},
  Map<String, Set<String>> banned = const {},
  Map<int, Map<String, String>> pins = const {},
  Set<String> acid = const {},
  Map<String, Map<CropGroup, int>> ownBreaks = const {},
  double Function(String key)? prefer,
}) {
  final ordered = [...parcels]..sort((a, b) => b.area.compareTo(a.area));
  final history = {
    for (final p in ordered) p.id: {...p.history},
  };
  final total = ordered.fold<int>(0, (sum, p) => sum + p.area);
  final shares = habitualShares(season, [
    for (final p in parcels) (area: p.area, history: p.history),
  ]);
  final choice = {
    ...wanted,
    for (final e in limits.entries)
      if (e.value.min != null) e.key,
  }.toList();
  final plan = <int, Map<String, String>>{};
  for (var year = season; year < season + years; year++) {
    final covered = <String, int>{};
    for (final p in ordered) {
      final known = history[p.id]![year];
      if (known != null) covered[known] = (covered[known] ?? 0) + p.area;
    }
    final picked = plan[year] = <String, String>{};
    // crops set by hand come first, the rest is chosen around them
    for (final p in ordered) {
      final key = pins[year]?[p.id];
      if (key == null || history[p.id]![year] != null) continue;
      picked[p.id] = history[p.id]![year] = key;
      covered[key] = (covered[key] ?? 0) + p.area;
    }
    for (final (index, p) in ordered.indexed) {
      final past = history[p.id]!;
      if (past[year] != null) continue;
      if (fixed.contains(p.id) || stays(year, past)) continue;
      final no = banned[p.id] ?? const <String>{};
      final last = past[year - 1];
      String? key;
      if (sequence.isNotEmpty) {
        final at = last == null ? -1 : sequence.indexOf(last);
        final from = at < 0 ? index + year - season : at + 1;
        key = [
          for (var n = 0; n < sequence.length; n++)
            sequence[(from + n) % sequence.length],
        ].where((k) => !no.contains(k)).firstOrNull;
      } else {
        // how much of the season this crop still lacks
        double worth(Proposal x) {
          if (total == 0) return x.score.toDouble();
          if (prefer != null) return x.score + prefer(x.key);
          final short = (covered[x.key] ?? 0) < (limits[x.key]?.min ?? 0);
          final target = shares[x.key] ?? 1 / choice.length;
          return x.score +
              (short ? 80 : 0) +
              60 * (target - ((covered[x.key] ?? 0) + p.area / 2) / total);
        }

        final list =
            proposals(
                season: year,
                history: past,
                wanted: choice,
                soil: p.soil,
                breaks: ownBreaks[p.id] ?? breaks,
                acid: acid.contains(p.id),
              )
              ..removeWhere(
                (x) =>
                    no.contains(x.key) ||
                    x.advice.contains(Advice.tooLate) ||
                    (covered[x.key] ?? 0) + p.area >
                        (limits[x.key]?.max ?? total),
              )
              ..sort((a, b) => worth(b).compareTo(worth(a)));
        key = list.firstOrNull?.key;
      }
      if (key == null) continue;
      picked[p.id] = past[year] = key;
      covered[key] = (covered[key] ?? 0) + p.area;
    }
  }
  return plan;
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

/// [planRotation] where parcels of one group get the same crop: a group is
/// planned as one field with the history and soil of its largest parcel.
Map<int, Map<String, String>> planGrouped({
  required Map<String, String> groups,
  required List<PlanParcel> parcels,
  required Map<int, Map<String, String>> Function(
    List<PlanParcel> merged,
    Map<String, String> standsFor,
  )
  plan,
}) {
  final standsFor = <String, String>{};
  final merged = <String, PlanParcel>{};
  for (final p in [...parcels]..sort((a, b) => b.area.compareTo(a.area))) {
    final group = groups[p.id] ?? '';
    final head = group.isEmpty
        ? p.id
        : standsFor.values
                  .where((id) => (groups[id] ?? '') == group)
                  .firstOrNull ??
              p.id;
    standsFor[p.id] = head;
    final m = merged[head];
    merged[head] = m == null
        ? p
        : (id: m.id, area: m.area + p.area, history: m.history, soil: m.soil);
  }
  final out = plan(merged.values.toList(), standsFor);
  return {
    for (final year in out.entries)
      year.key: {
        for (final p in parcels)
          if (year.value[standsFor[p.id]] case final key?)
            if (p.history[year.key] == null) p.id: key,
      },
  };
}
