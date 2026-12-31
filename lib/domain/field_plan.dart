/// The crops of one parcel laid out on it as the farmer sows: long belts side
/// by side, in the order and of the sizes he gives. Nothing is chosen here.
library;

import 'dart:math';

import 'cut.dart';
import 'geo.dart';
import 'models.dart';
import 'shapes.dart';

/// A parcel to lay crops on.
class PlanField {
  const PlanField({
    required this.id,
    required this.area,
    required this.ground,
    this.classes = const [],
  });

  final String id;
  final Ares area;
  final Rings ground;
  final List<(String, Rings)> classes;
}

class PlanPiece {
  const PlanPiece(this.field, this.crop, this.area, this.shape, this.soil);

  final String field, crop;
  final Ares area;
  final Rings shape;

  /// The mean value of the ground under it, 0.5 to 6.
  final double soil;
}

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

  /// Ares passed by [t] metres along the parcel.
  double upToAt(double t) {
    final along = t - from;
    if (along <= 0) return 0;
    final i = along.floor();
    if (i >= width.length) return upTo.last;
    return upTo[i] + (along - i) * (upTo[i + 1] - upTo[i]);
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

  /// How thick a belt of so many ares comes out, in metres.
  double thickness(double ares) {
    final whole = width.fold(0.0, (a, b) => a + b);
    return whole == 0 ? 0 : ares * 100 / (whole / width.length);
  }

  /// Small crops as short narrow strips at one end of the parcel, the way
  /// potatoes are planted: between the two halves when the parcel is shared
  /// ([between] crops), else along its side. Asked of a
  /// parcel seen with its belts along it. Returns the shapes and the ground
  /// left over.
  (List<Rings>, Rings) corners(List<double> sizes, {required bool between}) {
    final turned = _turned(field.ground);
    // s runs along the belts, t across them
    final across = [for (final r in turned) ...r.map((p) => p.$1)];
    final left = across.reduce(min), right = across.reduce(max);
    final flatArea = areaOf(field.ground);
    final scale = flatArea == 0 ? 0.0 : field.area / flatArea;
    var rest = field.ground;
    var reached = 0.0;
    final shapes = <Rings>[];
    for (final size in sizes) {
      // about eight times as long as wide
      final wide = max(3.0, min(sqrt(size * 100 / 8), (to - from) * 0.8));
      final middle = at(field.area / 2) - wide / 2;
      final t1 = between ? middle : from - 1;
      final t2 = between ? middle + wide : from + wide;
      Rings slab(double deep) {
        final s1 = left - 1, s2 = left + deep;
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

  /// Ares passed up to a point of the ground.
  double aresAt(GeoPoint p) {
    final (x, y) = flat.toMetres(p);
    final along = x * u.$1 + y * u.$2 - from;
    if (along <= 0) return 0;
    final i = along.floor();
    if (i >= width.length) return upTo.last;
    return upTo[i] + (along - i) * (upTo[i + 1] - upTo[i]);
  }

  /// A point of the widest stretch of the cut after so many ares, away from
  /// its middle where the names are written.
  GeoPoint middle(double ares) {
    final t = at(ares).clamp(from + 0.5, to - 0.5);
    final spans = _spans(_turned(field.ground), t);
    if (spans.isEmpty) return field.ground.first.first;
    final (a, b) = spans.reduce((x, y) => y.$2 - y.$1 > x.$2 - x.$1 ? y : x);
    return _back(a + (b - a) * 0.22, t);
  }
}

/// The border after the crop [left]; [right] is the crop on its other side, or
/// null when free ground is there. Both count into the list laid out.
typedef Divide = ({int left, int? right, GeoPoint at});

/// Narrower than this a crop is a short plot at an end, not a belt.
const _narrowest = 10.0;

class ParcelLayout {
  ParcelLayout(this.field, {this.along = true})
    : _whole = _Strip(field, along: along);

  final PlanField field;
  final bool along;
  final _Strip _whole;

  /// Lays [crops] out in their order. What does not fit on the parcel is cut
  /// off.
  LaidParcel lay(List<(String, Ares)> crops) {
    var room = field.area.toDouble();
    final sizes = [
      for (final (_, area) in crops)
        () {
          final size = min(room, max(0.0, area.toDouble()));
          room -= size;
          return size;
        }(),
    ];
    final small = [
      for (var i = 0; i < crops.length; i++)
        if (sizes[i] > 0 && _whole.thickness(sizes[i]) < _narrowest) i,
    ];
    final belts = [
      for (var i = 0; i < crops.length; i++)
        if (sizes[i] > 0 && !small.contains(i)) i,
    ];
    final shapes = <int, Rings>{};
    var strip = _whole;
    if (small.isNotEmpty) {
      // the corner is set out as for belts along the parcel
      final (corners, ground) = (along ? _whole : _Strip(field, along: true))
          .corners([
            for (final i in small) sizes[i],
          ], between: belts.length > 1);
      for (var n = 0; n < small.length; n++) {
        shapes[small[n]] = corners[n];
      }
      final left = field.area - small.fold(0.0, (sum, i) => sum + sizes[i]);
      if (ground.isNotEmpty && left >= 1) {
        strip = _Strip._(
          PlanField(
            id: field.id,
            area: left.round(),
            ground: ground,
            classes: field.classes,
          ),
          _whole.flat,
          _whole.u,
        );
      }
    }
    final starts = <int, double>{};
    var passed = 0.0;
    for (final i in belts) {
      starts[i] = passed;
      shapes[i] = strip.between(passed, passed += sizes[i]);
    }
    return LaidParcel._(
      strip,
      [
        for (var i = 0; i < crops.length; i++)
          if (shapes[i] case final shape?)
            PlanPiece(
              field.id,
              crops[i].$1,
              sizes[i].round(),
              shape,
              starts[i] == null
                  ? strip.soil(0, sizes[i])
                  : strip.soil(starts[i]!, starts[i]! + sizes[i]),
            ),
      ],
      [
        for (final (n, i) in belts.indexed)
          if (starts[i]! + sizes[i] < strip.field.area - 0.5)
            (
              left: i,
              right: n + 1 < belts.length ? belts[n + 1] : null,
              at: strip.middle(starts[i]! + sizes[i]),
            ),
      ],
      starts,
      sizes,
    );
  }
}

class LaidParcel {
  LaidParcel._(
    this._strip,
    this.pieces,
    this.borders,
    this._starts,
    this._sizes,
  );

  final _Strip _strip;
  final List<PlanPiece> pieces;
  final List<Divide> borders;
  final Map<int, double> _starts;
  final List<double> _sizes;

  /// How wide the belt of the crop [i] is in metres; null for a short plot at
  /// an end.
  double? beltWidth(int i) {
    final start = _starts[i];
    return start == null
        ? null
        : _strip.at(start + _sizes[i]) - _strip.at(start);
  }

  /// The ares of the crops which change when [border] is taken to [to]: what
  /// one side gains the other loses, and neither gets too narrow to be a belt.
  /// With a [step] in metres, the working width of a drill, the belt left of
  /// the border becomes a whole number of passes wide.
  Map<int, Ares> drag(Divide border, GeoPoint to, {double? step}) {
    final left = border.left, right = border.right;
    final start = _starts[left]!;
    final end = right == null
        ? _strip.field.area.toDouble()
        : start + _sizes[left] + _sizes[right];
    final width = _strip.width.fold(0.0, (a, b) => a + b) / _strip.width.length;
    final least = (_narrowest * width / 100).ceilToDouble();
    final most = right == null ? end - start : end - start - least;
    if (most < least) return const {};
    var wanted = _strip.aresAt(to) - start;
    if (step != null && step > 0) {
      final zero = _strip.at(start);
      final metres = _strip.at(start + max(0.0, wanted)) - zero;
      final passes = max(1, (metres / step).round());
      wanted = _strip.upToAt(zero + passes * step) - start;
    }
    final size = wanted.clamp(least, most).round();
    return {left: size, ?right: (end - start).round() - size};
  }
}
