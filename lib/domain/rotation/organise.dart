/// Organising the season: the order of jobs, what lies next to what, what
/// the stores take and how the plan went. Hints only; nothing is changed.
library;

import 'dart:math';

import '../fields/geo.dart';

/// Metres between two points near each other.
double metresBetween(GeoPoint a, GeoPoint b) {
  const metre = 111320.0;
  final x = (b.lon - a.lon) * metre * cos(a.lat * pi / 180);
  final y = (b.lat - a.lat) * metre;
  return sqrt(x * x + y * y);
}

GeoPoint? centreOf(List<List<GeoPoint>> rings) {
  if (rings.isEmpty || rings.first.isEmpty) return null;
  return pointWithin(rings);
}

/// Metres from [p] to the line from [a] to [b].
double _toSegment(GeoPoint p, GeoPoint a, GeoPoint b) {
  const metre = 111320.0;
  final shrink = cos(a.lat * pi / 180);
  final bx = (b.lon - a.lon) * metre * shrink, by = (b.lat - a.lat) * metre;
  final px = (p.lon - a.lon) * metre * shrink, py = (p.lat - a.lat) * metre;
  final length = bx * bx + by * by;
  final t = length == 0 ? 0.0 : ((px * bx + py * by) / length).clamp(0.0, 1.0);
  final dx = px - t * bx, dy = py - t * by;
  return sqrt(dx * dx + dy * dy);
}

/// Whether two grounds share a border, within [metres]: a corner of one lies
/// that close to a side of the other.
bool adjoins(
  List<List<GeoPoint>> a,
  List<List<GeoPoint>> b, {
  double metres = 8,
}) {
  bool near(List<List<GeoPoint>> from, List<List<GeoPoint>> to) {
    var count = 0;
    for (final ring in from) {
      for (final p in ring) {
        for (final other in to) {
          for (var i = 0; i < other.length; i++) {
            if (_toSegment(p, other[i], other[(i + 1) % other.length]) <=
                metres) {
              // two corners make a side, one is only a touch
              if (++count >= 2) return true;
              break;
            }
          }
        }
      }
    }
    return false;
  }

  return near(a, b) || near(b, a);
}

enum Stage { plough, sow, harvest }

/// The place of a crop among the others at [stage]; the smaller goes first.
int stageRank(Stage stage, String crop) {
  const sowing = [
    'crops.spring_wheat',
    'crops.spring_barley',
    'crops.spring_oats',
    'crops.spring_triticale',
    'crops.peas',
    'crops.lupin',
    'crops.spring_rape',
    'crops.sugar_beet',
    'crops.fodder_beet',
    'crops.onion',
    'crops.carrot',
    'crops.potato',
    'crops.maize',
    'crops.soybean',
    'crops.cabbage',
    'crops.winter_rape',
    'crops.winter_barley',
    'crops.winter_rye',
    'crops.winter_triticale',
    'crops.winter_wheat',
  ];
  const harvest = [
    'crops.grass',
    'crops.alfalfa',
    'crops.clover',
    'crops.winter_barley',
    'crops.winter_rape',
    'crops.peas',
    'crops.winter_rye',
    'crops.spring_barley',
    'crops.winter_wheat',
    'crops.winter_triticale',
    'crops.spring_oats',
    'crops.spring_wheat',
    'crops.spring_triticale',
    'crops.spring_rape',
    'crops.lupin',
    'crops.onion',
    'crops.potato',
    'crops.soybean',
    'crops.maize',
    'crops.carrot',
    'crops.sugar_beet',
    'crops.fodder_beet',
    'crops.cabbage',
  ];
  final list = stage == Stage.harvest ? harvest : sowing;
  final i = list.indexOf(crop);
  return i < 0 ? list.length : i;
}

typedef Job = ({String parcel, String crop, int area, GeoPoint? at});

/// The jobs of a stage in order: one crop after another, so that the machine
/// is set once, and within a crop always the nearest field from where the
/// last job ended. Also the metres driven straight from field to field.
(List<Job>, double) workQueue(Stage stage, List<Job> jobs, {GeoPoint? home}) {
  final crops = {for (final j in jobs) j.crop}.toList()
    ..sort((a, b) {
      final by = stageRank(stage, a).compareTo(stageRank(stage, b));
      return by != 0 ? by : a.compareTo(b);
    });
  final out = <Job>[];
  var here = home;
  var metres = 0.0;
  for (final crop in crops) {
    final left = [
      for (final j in jobs)
        if (j.crop == crop) j,
    ];
    while (left.isNotEmpty) {
      var best = 0;
      var near = double.infinity;
      for (final (i, j) in left.indexed) {
        final d = here == null || j.at == null
            ? double.infinity
            : metresBetween(here, j.at!);
        if (d < near) {
          near = d;
          best = i;
        }
      }
      final job = left.removeAt(best);
      if (near.isFinite) metres += near;
      here = job.at ?? here;
      out.add(job);
    }
  }
  return (out, metres);
}

/// Pairs of different parcels with the same crop which share a border.
List<(String, String, String)> mergeable(
  List<({String parcel, String crop, List<List<GeoPoint>> rings})> fields,
) {
  final out = <(String, String, String)>[];
  for (var i = 0; i < fields.length; i++) {
    for (var j = i + 1; j < fields.length; j++) {
      final a = fields[i], b = fields[j];
      if (a.crop != b.crop || a.parcel == b.parcel) continue;
      if (adjoins(a.rings, b.rings)) out.add((a.crop, a.parcel, b.parcel));
    }
  }
  return out;
}

/// Crops carted home in bulk: better close to the yard.
const heavyCrops = {
  'crops.maize',
  'crops.sugar_beet',
  'crops.fodder_beet',
  'crops.potato',
};

/// Heavy crops more than [far] metres from home: parcel, crop and metres.
List<(String, String, int)> farHeavy(
  List<Job> jobs,
  GeoPoint home, {
  double far = 2000,
}) => [
  for (final j in jobs)
    if (heavyCrops.contains(j.crop) && j.at != null)
      if (metresBetween(home, j.at!) case final d when d > far)
        (j.parcel, j.crop, d.round()),
];

/// What a plan said and what came of it, one line per parcel and crop.
typedef PlanLine = ({
  String parcel,
  String crop,
  int planned,
  int grown,
  bool sown,
  bool ended,
});

List<PlanLine> compare(
  List<({String parcel, String crop, int area})> planned,
  List<({String parcel, String crop, int area, bool sown, bool ended})> grown,
) {
  final keys = <(String, String)>{
    for (final p in planned) (p.parcel, p.crop),
    for (final g in grown) (g.parcel, g.crop),
  };
  return [
    for (final (parcel, crop) in keys)
      () {
        final mine = [
          for (final g in grown)
            if (g.parcel == parcel && g.crop == crop) g,
        ];
        return (
          parcel: parcel,
          crop: crop,
          planned: planned
              .where((p) => p.parcel == parcel && p.crop == crop)
              .fold(0, (sum, p) => sum + p.area),
          grown: mine.fold(0, (sum, g) => sum + g.area),
          sown: mine.isNotEmpty && mine.every((g) => g.sown),
          ended: mine.isNotEmpty && mine.every((g) => g.ended),
        );
      }(),
  ];
}
