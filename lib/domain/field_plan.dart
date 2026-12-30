/// The field planner: so many hectares of every crop are laid out over the
/// parcels. The soil values are rules of thumb of farming,
/// no norm of the agency.
library;

import 'dart:math';

import 'cut.dart';
import 'geo.dart';
import 'models.dart';
import 'rotation.dart';
import 'shapes.dart';

/// A parcel to be planned.
class PlanField {
  const PlanField({
    required this.id,
    required this.area,
    required this.ground,
    this.classes = const [],
    this.history = const {},
    this.access,
    this.before = const {},
  });

  final String id;

  /// What can be farmed, as on record.
  final Ares area;

  /// The outline of it.
  final Rings ground;

  /// Fields of the land classes: name and shape.
  final List<(String, Rings)> classes;
  final Map<int, String> history;

  /// The edge one drives in over.
  final (GeoPoint, GeoPoint)? access;

  /// Crops an earlier plan of this season put here; they like to stay.
  final Set<String> before;
}

/// One crop on one parcel.
class PlanPiece {
  const PlanPiece(this.field, this.crop, this.area, this.shape, this.soil);

  final String field, crop;
  final Ares area;
  final Rings shape;

  /// The mean value of the ground under it, 0.5 to 6.
  final double soil;
}

typedef FieldPlan = ({
  /// By parcel, in the order they lie.
  List<PlanPiece> pieces,

  /// Ares which found no place.
  Map<String, Ares> missing,

  /// Ares of a parcel left without a crop.
  Map<String, Ares> idle,
});

/// How good the ground of a class is.
double soilValue(String name) => switch (name) {
  'RI' || 'RII' => 6,
  'RIIIa' => 5.5,
  'RIIIb' => 5,
  'RIVa' => 4,
  'RIVb' => 3,
  'RV' => 2,
  'RVI' => 1,
  'RVIz' => 0.5,
  _ => 3,
};

/// The ground a crop asks for to do well.
double soilNeed(String crop) => switch (crop) {
  'crops.sugar_beet' || 'crops.onion' => 5,
  'crops.winter_wheat' || 'crops.winter_rape' || 'crops.alfalfa' => 4.5,
  'crops.winter_barley' || 'crops.spring_wheat' || 'crops.soybean' => 4,
  'crops.spring_barley' || 'crops.peas' => 3.5,
  'crops.winter_triticale' ||
  'crops.spring_triticale' ||
  'crops.spring_oats' ||
  'crops.potato' => 2.5,
  'crops.grass' => 2,
  'crops.winter_rye' || 'crops.lupin' => 1.5,
  _ => 3,
};

/// A parcel seen along its length: how much ground every metre of it holds and
/// how good that is.
/// A parcel seen across its cuts: how much ground every metre holds and how
/// good that is. Every piece is a straight belt of it.
class _Strip {
  _Strip._(this.field, this.flat, this.u) {
    final ground = _turned(field.ground);
    final ts = [for (final r in ground) ...r.map((p) => p.$2)];
    from = ts.reduce(min);
    to = ts.reduce(max);
    final soils = [
      for (final (name, rings) in field.classes)
        (soilValue(name), _turned(rings)),
    ];
    for (var t = from + 0.5; t < to; t++) {
      var metres = 0.0, weight = 0.0, worth = 0.0;
      for (final (a, b) in _spans(ground, t)) {
        metres += b - a;
        for (final (value, rings) in soils) {
          for (final (c, d) in _spans(rings, t)) {
            final both = max(0.0, min(b, d) - max(a, c));
            weight += both;
            worth += both * value;
          }
        }
      }
      width.add(metres);
      value.add(weight == 0 ? 3 : worth / weight);
    }
    final whole = width.fold(0.0, (a, b) => a + b);
    // ares as on record for every square metre drawn
    final scale = whole == 0 ? 0.0 : field.area / whole;
    var sum = 0.0;
    upTo = [0, for (final w in width) sum += w * scale];
  }

  /// With a way in the cuts run away from its edge, so that every belt reaches
  /// it. Without one the belts run along the parcel, unless the ground changes
  /// clearly more the other way.
  factory _Strip(PlanField field) {
    final flat = Flat(field.ground.first.first);
    if (field.access case (final a, final b)) {
      final (ax, ay) = flat.toMetres(a);
      final (bx, by) = flat.toMetres(b);
      final d = sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
      if (d > 0) {
        return _Strip._(field, flat, ((bx - ax) / d, (by - ay) / d));
      }
    }
    // the box of the least area around the parcel, set on one of its edges
    var least = double.infinity;
    var across = (1.0, 0.0);
    for (final ring in field.ground) {
      final corners = [for (final p in ring) flat.toMetres(p)];
      for (var i = 0, j = corners.length - 1; i < corners.length; j = i++) {
        final dx = corners[i].$1 - corners[j].$1;
        final dy = corners[i].$2 - corners[j].$2;
        final d = sqrt(dx * dx + dy * dy);
        if (d < 1) continue;
        final e = (dx / d, dy / d);
        double reach(double x, double y) {
          final all = [for (final c in corners) c.$1 * x + c.$2 * y];
          return all.reduce(max) - all.reduce(min);
        }

        final long = reach(e.$1, e.$2), wide = reach(-e.$2, e.$1);
        if (long * wide < least - 1) {
          least = long * wide;
          // towards the short side of the box
          across = long > wide ? (-e.$2, e.$1) : e;
        }
      }
    }
    final along = _Strip._(field, flat, across);
    final other = _Strip._(field, flat, (-across.$2, across.$1));
    return other.spread > along.spread + 0.25 ? other : along;
  }

  /// How much the ground differs from belt to belt.
  double get spread {
    final whole = width.fold(0.0, (a, b) => a + b);
    if (whole == 0) return 0;
    var mean = 0.0, square = 0.0;
    for (var i = 0; i < width.length; i++) {
      mean += width[i] * value[i] / whole;
      square += width[i] * value[i] * value[i] / whole;
    }
    return max(0, square - mean * mean);
  }

  final PlanField field;
  final Flat flat;
  final (double, double) u;
  late final double from, to;
  final width = <double>[], value = <double>[];

  /// Ares passed by every metre from the start.
  late final List<double> upTo;

  /// Across and along the parcel.
  List<List<(double, double)>> _turned(Rings rings) => [
    for (final ring in rings)
      [
        for (final p in ring)
          if (flat.toMetres(p) case (final x, final y))
            (x * u.$2 - y * u.$1, x * u.$1 + y * u.$2),
      ],
  ];

  GeoPoint _back(double s, double t) =>
      flat.toGeo(s * u.$2 + t * u.$1, -s * u.$1 + t * u.$2);

  static List<(double, double)> _spans(
    List<List<(double, double)>> rings,
    double t,
  ) {
    final cross = <double>[];
    for (final ring in rings) {
      for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
        final a = ring[i], b = ring[j];
        if ((a.$2 > t) != (b.$2 > t)) {
          cross.add(a.$1 + (b.$1 - a.$1) * (t - a.$2) / (b.$2 - a.$2));
        }
      }
    }
    cross.sort();
    return [
      for (var i = 0; i + 1 < cross.length; i += 2) (cross[i], cross[i + 1]),
    ];
  }

  /// The mean value of the ground between two ares counts.
  double soil(double a, double b) {
    var sum = 0.0, weight = 0.0;
    for (var i = 0; i < value.length; i++) {
      final part = max(0.0, min(b, upTo[i + 1]) - max(a, upTo[i]));
      sum += part * value[i];
      weight += part;
    }
    return weight == 0 ? 3 : sum / weight;
  }

  /// How far along the parcel so many ares reach.
  double at(double ares) {
    for (var i = 0; i < width.length; i++) {
      if (upTo[i + 1] >= ares) {
        final step = upTo[i + 1] - upTo[i];
        return from + i + (step == 0 ? 0 : (ares - upTo[i]) / step);
      }
    }
    return to;
  }

  /// The ground between two ares counts.
  Rings between(double a, double b) {
    if (a <= 0.5 && b >= field.area - 0.5) return field.ground;
    final low = a <= 0.5 ? from - 10 : at(a);
    final high = b >= field.area - 0.5 ? to + 10 : at(b);
    final slab = [
      _back(-100000, low),
      _back(100000, low),
      _back(100000, high),
      _back(-100000, high),
    ];
    final outside = without(field.ground, [slab]);
    return outside.isEmpty ? field.ground : without(field.ground, outside);
  }
}

/// Lays [wanted] ares of every crop out over [fields] for [season]. No piece is
/// smaller than [least]: a rest smaller than that goes with its neighbour.
FieldPlan planFields({
  required int season,
  required List<PlanField> fields,
  required Map<String, Ares> wanted,
  Ares least = 30,
}) {
  final strips = [
    for (final f in fields)
      if (f.ground.isNotEmpty && f.area > 0) _Strip(f),
  ];
  // what is still free of every parcel, in ares from its start
  final free = {for (final s in strips) s: (0.0, s.field.area.toDouble())};
  final taken = {for (final s in strips) s: <(String, double)>[]};
  final missing = <String, Ares>{};

  double rotation(_Strip s, String crop) =>
      proposals(
        season: season,
        history: s.field.history,
        wanted: [crop],
      ).firstOrNull?.score.toDouble() ??
      0;

  // the crops which ask the most pick first
  final order = wanted.keys.toList()
    ..sort((a, b) {
      final need = soilNeed(b).compareTo(soilNeed(a));
      return need != 0 ? need : wanted[b]!.compareTo(wanted[a]!);
    });
  for (final crop in order) {
    var left = wanted[crop]!.toDouble();
    while (left >= 1) {
      (_Strip, double, double, double)? best;
      for (final s in strips) {
        final (lo, hi) = free[s]!;
        final room = hi - lo;
        if (room < 1) continue;
        // a small wish is met only by a whole small parcel
        var take = min(left, room);
        if (room - take < least) take = room;
        if (take - left >= least) continue;
        if (take < least && take < room) continue;
        for (final (a, b) in [(lo, lo + take), (hi - take, hi)]) {
          final value = s.soil(a, b), need = soilNeed(crop);
          final score =
              -30 * max(0.0, need - value) -
              5 * max(0.0, value - need) +
              rotation(s, crop) +
              (s.field.before.contains(crop) ? 40 : 0) +
              // whole fields, and as few pieces of a crop as can be
              (take >= room - 0.5 ? 6 : 0) +
              30 * min(1.0, take / wanted[crop]!);
          if (best == null || score > best.$4) best = (s, a, b, score);
        }
      }
      if (best == null) break;
      final (s, a, b, _) = best;
      final (lo, hi) = free[s]!;
      free[s] = a == lo ? (b, hi) : (lo, a);
      taken[s]!.add((crop, b - a));
      left -= b - a;
    }
    if (left >= 1) missing[crop] = left.round();
  }

  final pieces = <PlanPiece>[];
  final idle = <String, Ares>{};
  for (final s in strips) {
    final list = taken[s]!;
    final rest = s.field.area - list.fold(0.0, (sum, p) => sum + p.$2);
    if (rest >= 1) idle[s.field.id] = rest.round();
    if (list.isEmpty) continue;
    // better crops to the better end
    final half = s.field.area / 2;
    final rising = s.soil(0, half) <= s.soil(half, s.field.area.toDouble());
    final lain = [...list]
      ..sort(
        (a, b) => (rising ? 1 : -1) * soilNeed(a.$1).compareTo(soilNeed(b.$1)),
      );
    var passed = 0.0;
    for (final (crop, size) in lain) {
      final a = passed;
      passed += size;
      pieces.add(
        PlanPiece(
          s.field.id,
          crop,
          size.round(),
          s.between(a, a + size),
          s.soil(a, a + size),
        ),
      );
    }
  }
  return (pieces: pieces, missing: missing, idle: idle);
}
