/// The field planner: so many hectares of every crop are laid out over the
/// parcels. The soil values are rules of thumb of farming,
/// no norm of the agency.
library;

import 'dart:math';

import 'cut.dart';
import 'geo.dart';
import 'models.dart';
import 'rotation.dart';
import 'soil.dart';
import 'shapes.dart';

/// What a plan leans towards: how the farmer split his parcels before, the
/// ground, or as few pieces as can be.
enum PlanStyle { habit, soil, whole }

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
    this.shares = const [],
    this.grown = const {},
    this.soil,
    this.breaks = defaultBreaks,
    this.acid = false,
    this.banned = const {},
    this.fixed = false,
    this.set,
  });

  final String id;

  /// What can be farmed, as on record.
  final Ares area;

  /// The outline of it.
  final Rings ground;

  /// Fields of the land classes: name and shape.
  final List<(String, Rings)> classes;
  final Map<int, String> history;

  /// The two ends of the stretch of the edge one drives in over; it need not
  /// be the whole side. Twice the same point is a narrow gate.
  final (GeoPoint, GeoPoint)? access;

  /// Crops an earlier plan of this season put here; they like to stay.
  final Set<String> before;

  /// How the parcel was last shared, as parts of the whole.
  final List<double> shares;

  /// Crops which grew here in earlier seasons.
  final Set<String> grown;

  /// What the crop rotation knows of the parcel.
  final SoilCategory? soil;
  final Map<CropGroup, int> breaks;
  final bool acid, fixed;

  /// Crops which must not go here.
  final Set<String> banned;

  /// The crop the farmer has set here by hand in the rotation.
  final String? set;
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

/// How good the ground of a class is. Meadows and pastures count like arable
/// land of the same number.
double soilValue(String name) =>
    switch (name.replaceFirst(RegExp('^(R|Ł|Ps|Ls)'), '')) {
      'I' || 'II' => 6,
      'IIIa' => 5.5,
      'III' || 'IIIb' => 5,
      'IVa' => 4,
      'IV' => 3.5,
      'IVb' => 3,
      'V' => 2,
      'VI' => 1,
      'VIz' => 0.5,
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
/// Roughly when a crop leaves the field, as a month of the year.
double harvestMonth(String crop) => switch (crop) {
  'crops.grass' || 'crops.alfalfa' || 'crops.clover' => 5,
  'crops.winter_barley' => 7,
  'crops.winter_rape' => 7.3,
  'crops.winter_rye' => 7.6,
  'crops.winter_triticale' => 7.8,
  'crops.potato' => 9,
  'crops.maize' => 10,
  'crops.sugar_beet' || 'crops.fodder_beet' => 10.5,
  _ => 8,
};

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

  /// The cuts always follow the sides of the parcel: across its length, which
  /// gives short solid pieces, or [along] it, which gives long ones.
  factory _Strip(PlanField field, {required bool along}) {
    final flat = Flat(field.ground.first.first);
    // the box of the least area around the parcel, set on one of its edges
    var least = double.infinity;
    var long = (0.0, 1.0);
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

        final one = reach(e.$1, e.$2), two = reach(-e.$2, e.$1);
        if (one * two < least - 1) {
          least = one * two;
          long = one > two ? e : (-e.$2, e.$1);
        }
      }
    }
    // always the same way round, however the outline was drawn
    if (long.$2 < 0 || (long.$2 == 0 && long.$1 < 0)) {
      long = (-long.$1, -long.$2);
    }
    return _Strip._(field, flat, along ? (long.$2, -long.$1) : long);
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

  /// The stretch one drives in over, across and along the cuts.
  ((double, double), (double, double))? get gate {
    if (field.access case (final a, final b)) {
      final [ends] = _turned([
        [a, b],
      ]);
      return (ends.first, ends.last);
    }
    return null;
  }

  /// How thick a belt of so many ares comes out, in metres.
  double thickness(double ares) {
    final whole = width.fold(0.0, (a, b) => a + b);
    return whole == 0 ? 0 : ares * 100 / (whole / width.length);
  }

  /// Small crops as short narrow strips at the end by the way in, the way
  /// potatoes are planted: between the two halves when the parcel is shared
  /// ([between] crops), else along the side away from the way in. Asked of a
  /// parcel seen with its belts along it. Returns the shapes and the ground
  /// left over.
  (List<Rings>, Rings) corners(List<double> sizes, {required bool between}) {
    final turned = _turned(field.ground);
    final across = [for (final r in turned) ...r.map((p) => p.$1)];
    final left = across.reduce(min), right = across.reduce(max);
    final way = gate;
    // s runs along the belts, t across them
    final wayS = way == null ? left : (way.$1.$1 + way.$2.$1) / 2;
    final wayT = way == null ? from : (way.$1.$2 + way.$2.$2) / 2;
    final startS = wayS - left <= right - wayS;
    final highT = wayT - from <= to - wayT;
    final flatArea = areaOf(field.ground);
    final scale = flatArea == 0 ? 0.0 : field.area / flatArea;
    var rest = field.ground;
    var reached = 0.0;
    final shapes = <Rings>[];
    for (final size in sizes) {
      // about eight times as long as wide
      final wide = max(3.0, min(sqrt(size * 100 / 8), (to - from) * 0.8));
      final middle = at(field.area / 2) - wide / 2;
      final t1 = between ? middle : (highT ? to - wide : from - 1);
      final t2 = between ? middle + wide : (highT ? to + 1 : from + wide);
      Rings slab(double deep) {
        final s1 = startS ? left - 1 : right - deep;
        final s2 = startS ? left + deep : right + 1;
        return [
          [_back(s1, t1), _back(s2, t1), _back(s2, t2), _back(s1, t2)],
        ];
      }

      var low = reached, high = right - left;
      var piece = <List<GeoPoint>>[];
      for (var i = 0; i < 24; i++) {
        final deep = (low + high) / 2;
        final outside = without(rest, slab(deep));
        piece = outside.isEmpty ? rest : without(rest, outside);
        if (areaOf(piece) * scale < size) {
          low = deep;
        } else {
          high = deep;
        }
      }
      reached = low;
      shapes.add(piece);
      rest = without(rest, piece);
    }
    return (shapes, rest);
  }

  /// Puts what is harvested first nearest the way in, going outwards from it.
  /// [start] is where the way in lies, in ares from the start of the parcel.
  List<(String, double, double)> fromGate(
    List<(String, double)> list,
    double start,
  ) {
    final sorted = [...list]
      ..sort((a, b) => harvestMonth(a.$1).compareTo(harvestMonth(b.$1)));
    final first = sorted.firstOrNull?.$2 ?? 0;
    double low = (start - first / 2).clamp(0.0, max(0.0, field.area - first));
    var high = low;
    var laid = <(String, double, double)>[];
    for (final (crop, size) in sorted) {
      final below = low, above = field.area - high;
      // the side with room; of two, the one nearer to the way in
      final up = above >= size - 0.5
          ? below < size - 0.5 || high - start <= start - low
          : below < size - 0.5 && above >= below;
      // room left on both sides of what lies already is brought to one
      final short = max(0.0, size - (up ? above : below));
      final shift = up ? -short : short;
      low += shift;
      high += shift;
      laid = [for (final (c, a, b) in laid) (c, a + shift, b + shift)];
      if (up) {
        laid.add((crop, high, high + size));
        high += size;
      } else {
        low -= size;
        laid.add((crop, low, low + size));
      }
    }
    return laid..sort((a, b) => a.$2.compareTo(b.$2));
  }
}

/// Lays [wanted] ares of every crop out over [fields] for [season]. A crop is
/// not split into parts smaller than [least], but a wish smaller than that is
/// kept as it is.
FieldPlan planFields({
  required int season,
  required List<PlanField> fields,
  required Map<String, Ares> wanted,
  Ares least = 30,
  bool along = true,
  PlanStyle style = PlanStyle.habit,
  Map<String, String> pinned = const {},
}) {
  final strips = [
    for (final f in fields)
      // a parcel left out of the rotation is not planned at all
      if (f.ground.isNotEmpty && f.area > 0 && !f.fixed)
        _Strip(f, along: along),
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
        soil: s.field.soil,
        breaks: s.field.breaks,
        acid: s.field.acid,
      ).firstOrNull?.score.toDouble() ??
      0;

  // the best pair of a crop and a parcel is taken again and again, so that
  // whole parcels go to one crop before any parcel is shared
  final left = {
    for (final e in wanted.entries)
      if (e.value > 0) e.key: e.value.toDouble(),
  };
  while (true) {
    (_Strip, String, double, double, double)? best;
    for (final MapEntry(key: crop, value: wish) in left.entries) {
      if (wish < 1) continue;
      final smallest = min(least, wanted[crop]!).toDouble();
      final pin = pinned[crop];
      for (final s in strips) {
        final (lo, hi) = free[s]!;
        final room = hi - lo;
        if (room < 1) continue;
        if (s.field.banned.contains(crop)) continue;
        // an orchard or grass of some years stays as it is
        if (stays(season, s.field.history) &&
            s.field.history[season - 1] != crop) {
          continue;
        }
        // a pin to a parcel which is not there holds nothing
        if (pin != null &&
            pin != s.field.id &&
            strips.any((x) => x.field.id == pin)) {
          continue;
        }
        final near = max(min(least.toDouble(), room / 10), 0.5);
        // the wish and the ground all but the same; a scrap left over joins
        // the crop at the end, unless something small still takes it
        final fits = (wish - room).abs() <= near && room >= smallest - 0.5;
        var take = min(wish, room);
        // the rest of a wish must not end up as a scrap elsewhere
        if (!fits && wish - take > 0 && wish - take < least) {
          take = wish - least;
        }
        if (take < smallest - 0.5 && take < room) continue;
        final untouched = room >= s.field.area - 0.5;
        for (final (a, b) in [(lo, lo + take), (hi - take, hi)]) {
          final value = s.soil(a, b), need = soilNeed(crop);
          final share = take / s.field.area;
          final usual =
              style == PlanStyle.habit &&
              share < 0.95 &&
              s.field.shares.any((x) => (x - share).abs() <= 0.08);
          // a small plot goes where it used to be
          final spot =
              style == PlanStyle.habit &&
              wanted[crop]! < least &&
              s.field.grown.contains(crop);
          final ground = style == PlanStyle.soil ? 60 : 15;
          final score =
              (pin != null ? 1000 : 0) +
              (usual ? 60 : 0) +
              (spot ? 250 : 0) +
              // a whole parcel first, then a crop in one piece
              (fits ? (untouched ? 200.0 : 120.0) : 0) +
              (!fits && wish <= room ? 40 : 0) +
              60 * take / s.field.area +
              take / 100 -
              ground * max(0.0, need - value) -
              ground / 5 * max(0.0, value - need) +
              rotation(s, crop) +
              (s.field.set == crop ? 500 : 0) +
              (s.field.before.contains(crop) ? 40 : 0);
          if (best == null || score > best.$5) best = (s, crop, a, b, score);
        }
      }
    }
    if (best == null) break;
    final (s, crop, a, b, _) = best;
    final (lo, hi) = free[s]!;
    free[s] = a == lo ? (b, hi) : (lo, a);
    taken[s]!.add((crop, b - a));
    // what a whole parcel leaves of a wish, or gives above it, is let go
    final over = left[crop]! - (b - a);
    final gone =
        b - a >= hi - lo - 0.5 &&
        over.abs() <= min(least.toDouble(), (hi - lo) / 10);
    left[crop] = gone && over < 1 ? 0 : over;
  }
  for (final e in left.entries) {
    if (e.value >= 1) missing[e.key] = e.value.round();
  }

  // a scrap of a parcel joins a piece many times its size
  for (final list in taken.entries) {
    if (list.value.isEmpty) continue;
    final rest = list.key.field.area - list.value.fold(0.0, (n, p) => n + p.$2);
    var most = 0;
    for (var i = 1; i < list.value.length; i++) {
      if (list.value[i].$2 > list.value[most].$2) most = i;
    }
    final (crop, size) = list.value[most];
    // only what nobody would leave unsown; wishes stay as given
    if (rest > 0 && rest < min(5.0, size / 10 + 0.5)) {
      list.value[most] = (crop, size + rest);
    }
  }

  final pieces = <PlanPiece>[];
  final idle = <String, Ares>{};
  for (final s in strips) {
    final list = taken[s]!;
    final rest = s.field.area - list.fold(0.0, (sum, p) => sum + p.$2);
    if (rest >= 1) idle[s.field.id] = rest.round();
    if (list.isEmpty) continue;

    // what would come out as a thread goes into a corner instead
    var strip = s;
    var belts = list;
    final small = [
      for (final p in list)
        if (s.thickness(p.$2) < 10) p,
    ];
    if (small.isNotEmpty) {
      // the corner is set out as for belts along the parcel
      final (shapes, ground) = (along ? s : _Strip(s.field, along: true))
          .corners([
            for (final p in small) p.$2,
          ], between: list.length - small.length > 1);
      for (var i = 0; i < small.length; i++) {
        final (crop, size) = small[i];
        pieces.add(
          PlanPiece(s.field.id, crop, size.round(), shapes[i], s.soil(0, size)),
        );
      }
      belts = [
        for (final p in list)
          if (!small.contains(p)) p,
      ];
      final area = s.field.area - small.fold(0.0, (sum, p) => sum + p.$2);
      if (belts.isEmpty || ground.isEmpty || area < 1) continue;
      strip = _Strip._(
        PlanField(
          id: s.field.id,
          area: area.round(),
          ground: ground,
          classes: s.field.classes,
          access: s.field.access,
        ),
        s.flat,
        s.u,
      );
    }

    final area = strip.field.area.toDouble();
    final way = strip.gate;
    var covers = false;
    var at = 0.0;
    if (way != null) {
      final t1 = min(way.$1.$2, way.$2.$2), t2 = max(way.$1.$2, way.$2.$2);
      final whole = strip.to - strip.from;
      covers = min(t2, strip.to) - max(t1, strip.from) >= 0.8 * whole;
      final middle = (t1 + t2) / 2;
      for (var i = 0; i < strip.width.length; i++) {
        if (strip.from + i < middle) at = strip.upTo[i + 1];
      }
    }
    final List<(String, double, double)> laid;
    if (way != null && !covers) {
      laid = strip.fromGate(belts, at);
    } else {
      // better crops to the better end
      final rising = strip.soil(0, area / 2) <= strip.soil(area / 2, area);
      final lain = [...belts]
        ..sort(
          (a, b) =>
              (rising ? 1 : -1) * soilNeed(a.$1).compareTo(soilNeed(b.$1)),
        );
      var passed = 0.0;
      laid = [for (final (crop, size) in lain) (crop, passed, passed += size)];
    }
    for (final (crop, a, b) in laid) {
      pieces.add(
        PlanPiece(
          s.field.id,
          crop,
          (b - a).round(),
          strip.between(a, b),
          strip.soil(a, b),
        ),
      );
    }
  }
  return (pieces: pieces, missing: missing, idle: idle);
}
