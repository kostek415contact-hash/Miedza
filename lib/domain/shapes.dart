/// Geometry of agricultural parcels, handled the way eWniosekPlus does: a
/// drawn crop is split with a line and touching crops are merged.
library;

import 'dart:math';

import 'package:clipper2/clipper2.dart';

import 'cut.dart';
import 'geo.dart';

typedef Rings = List<List<GeoPoint>>;
typedef _P = (double, double);

/// Lengths of the inside of [rings] on the horizontal line at [y].
List<(double, double)> _spans(List<List<_P>> rings, double y) {
  final xs = <double>[];
  for (final r in rings) {
    for (var i = 0, j = r.length - 1; i < r.length; j = i++) {
      final a = r[i], b = r[j];
      if ((a.$2 > y) != (b.$2 > y)) {
        xs.add(a.$1 + (y - a.$2) * (b.$1 - a.$1) / (b.$2 - a.$2));
      }
    }
  }
  xs.sort();
  return [for (var i = 0; i + 1 < xs.length; i += 2) (xs[i], xs[i + 1])];
}

List<List<_P>> _metres(Rings rings, Flat flat) => [
  for (final r in rings) [for (final p in r) flat.toMetres(p)],
];

/// Whether the boxes around two shapes do not meet: a cheap answer for the
/// many parcels which a drawing does not touch.
bool _apart(Rings a, Rings b) {
  (double, double, double, double) box(Rings rings) {
    var s = 90.0, n = -90.0, w = 180.0, e = -180.0;
    for (final r in rings) {
      for (final p in r) {
        s = min(s, p.lat);
        n = max(n, p.lat);
        w = min(w, p.lon);
        e = max(e, p.lon);
      }
    }
    return (s, n, w, e);
  }

  final (south, north, west, east) = box(a);
  final (s, n, w, e) = box(b);
  return north < s || n < south || east < w || e < west;
}

/// Square metres inside [shape], or inside both [shape] and [within]. Measured
/// in thin horizontal strips; holes and several pieces are fine.
double areaOf(Rings shape, [Rings? within]) {
  if (shape.isEmpty || (within != null && within.isEmpty)) return 0;
  if (within != null && _apart(shape, within)) return 0;
  final flat = Flat(shape.first.first);
  final a = _metres(shape, flat);
  final b = within == null ? null : _metres(within, flat);
  final ys = a.expand((r) => r).map((p) => p.$2);
  final low = ys.reduce(min), high = ys.reduce(max);
  const rows = 1500;
  final step = (high - low) / rows;
  var sum = 0.0;
  for (var i = 0; i < rows; i++) {
    final y = low + (i + 0.5) * step;
    final mine = _spans(a, y);
    if (b == null) {
      for (final (x, z) in mine) {
        sum += z - x;
      }
    } else {
      final theirs = _spans(b, y);
      for (final (x, z) in mine) {
        for (final (u, v) in theirs) {
          sum += max(0, min(z, v) - max(x, u));
        }
      }
    }
  }
  return sum * step;
}

/// What of [shape] lies on [grounds]; all of it when it touches none.
Rings onGround(Rings shape, List<Rings> grounds) {
  if (shape.isEmpty) return shape;
  Rings? kept;
  for (final ground in grounds) {
    if (areaOf(shape, ground) < 20) continue;
    // one parcel at a time, so that neighbours do not cancel each other out
    final outside = without(shape, ground);
    final inside = outside.isEmpty ? shape : without(shape, outside);
    kept = [...?kept, ...inside];
  }
  return kept ?? shape;
}

/// What is left of [shape] without [cut]. Holes come out as rings of their
/// own, the way [areaOf] and the maps read them.
Rings without(Rings shape, Rings cut) {
  if (shape.isEmpty || cut.isEmpty) return shape;
  final flat = Flat(shape.first.first);
  // centimetres, as the clipping works on whole numbers
  List<Path64> paths(Rings rings) => [
    for (final r in _metres(rings, flat))
      [for (final (x, y) in r) Point64((x * 100).round(), (y * 100).round())],
  ];
  final left = Clipper.difference(
    subject: paths(shape),
    clip: paths(cut),
    fillRule: FillRule.evenOdd,
  );
  final rings = [
    for (final r in left) [for (final p in r) flat.toGeo(p.x / 100, p.y / 100)],
  ];
  // crumbs along a shared border are no field
  return [
    for (final r in rings)
      if (areaOf([r]) >= 20) r,
  ];
}

/// Where the segments ab and cd cross, as the fraction of each.
(double, double)? _cross(_P a, _P b, _P c, _P d) {
  final rx = b.$1 - a.$1, ry = b.$2 - a.$2;
  final sx = d.$1 - c.$1, sy = d.$2 - c.$2;
  final den = rx * sy - ry * sx;
  if (den.abs() < 1e-9) return null;
  final t = ((c.$1 - a.$1) * sy - (c.$2 - a.$2) * sx) / den;
  final u = ((c.$1 - a.$1) * ry - (c.$2 - a.$2) * rx) / den;
  return t >= 0 && t < 1 && u >= 0 && u < 1 ? (t, u) : null;
}

/// Cuts [shape] with the line [path], which starts and ends outside it and
/// goes through every piece at most once. Null when the line does not do that.
(Rings, Rings)? splitShape(Rings shape, List<GeoPoint> path) {
  if (shape.isEmpty || path.length < 2) return null;
  if (insideOutline(path.first, shape) || insideOutline(path.last, shape)) {
    return null;
  }
  final flat = Flat(shape.first.first);
  final line = [for (final p in path) flat.toMetres(p)];
  final left = <List<_P>>[], right = <List<_P>>[];
  var cuts = 0;
  for (final ring in _metres(shape, flat)) {
    // the source files close a ring by repeating its first point
    final r = [...ring];
    if (r.length > 3 && r.first == r.last) r.removeLast();
    // (edge of the ring, along it, segment of the line, along it, point)
    final hits = <(int, double, int, double, _P)>[];
    for (var i = 0; i < r.length; i++) {
      final a = r[i], b = r[(i + 1) % r.length];
      for (var k = 0; k + 1 < line.length; k++) {
        if (_cross(a, b, line[k], line[k + 1]) case (final t, final u)) {
          hits.add((
            i,
            t,
            k,
            u,
            (a.$1 + (b.$1 - a.$1) * t, a.$2 + (b.$2 - a.$2) * t),
          ));
        }
      }
    }
    if (hits.isEmpty) {
      (_leftOf(r.first, line) ? left : right).add(r);
      continue;
    }
    if (hits.length != 2) return null;
    cuts++;
    hits.sort((x, y) => (x.$3 + x.$4).compareTo(y.$3 + y.$4));
    final enter = hits[0], leave = hits[1];
    final inside = [
      enter.$5,
      ...line.sublist(enter.$3 + 1, leave.$3 + 1),
      leave.$5,
    ];
    // the corners of the ring passed when walking forward from one hit to
    // the other
    List<_P> walk((int, double, int, double, _P) from, int to, double at) {
      final out = <_P>[];
      var i = from.$1;
      if (i == to && at > from.$2) return out;
      do {
        i = (i + 1) % r.length;
        out.add(r[i]);
      } while (i != to);
      return out;
    }

    final one = [...inside, ...walk(leave, enter.$1, enter.$2)];
    final two = [...inside.reversed, ...walk(enter, leave.$1, leave.$2)];
    // which of them lies to the left of the line
    final oneLeft = _signed(one) > 0;
    left.add(oneLeft ? one : two);
    right.add(oneLeft ? two : one);
  }
  if (cuts == 0 || left.isEmpty || right.isEmpty) return null;
  Rings back(List<List<_P>> rings) => [
    for (final r in rings) [for (final p in r) flat.toGeo(p.$1, p.$2)],
  ];
  return (back(left), back(right));
}

double _signed(List<_P> r) {
  var sum = 0.0;
  for (var i = 0; i < r.length; i++) {
    final a = r[i], b = r[(i + 1) % r.length];
    sum += a.$1 * b.$2 - b.$1 * a.$2;
  }
  return sum;
}

double _distance(_P p, _P a, _P b) {
  final dx = b.$1 - a.$1, dy = b.$2 - a.$2;
  final len = dx * dx + dy * dy;
  final t = len == 0
      ? 0.0
      : (((p.$1 - a.$1) * dx + (p.$2 - a.$2) * dy) / len).clamp(0.0, 1.0);
  final x = a.$1 + t * dx - p.$1, y = a.$2 + t * dy - p.$2;
  return sqrt(x * x + y * y);
}

bool _leftOf(_P p, List<_P> line) {
  var best = 0;
  for (var k = 1; k + 1 < line.length; k++) {
    if (_distance(p, line[k], line[k + 1]) <
        _distance(p, line[best], line[best + 1])) {
      best = k;
    }
  }
  final a = line[best], b = line[best + 1];
  return (b.$1 - a.$1) * (p.$2 - a.$2) - (b.$2 - a.$2) * (p.$1 - a.$1) > 0;
}

/// Whether two shapes share a piece of border: two points of one, a few metres
/// apart at least, lie within a metre of the other.
bool touching(Rings a, Rings b) {
  if (a.isEmpty || b.isEmpty) return false;
  final flat = Flat(a.first.first);
  final one = _metres(a, flat), two = _metres(b, flat);
  bool along(List<List<_P>> from, List<List<_P>> to) {
    final near = <_P>[];
    for (final r in from) {
      for (var i = 0; i < r.length; i++) {
        final p = r[i], q = r[(i + 1) % r.length];
        final length = sqrt(pow(q.$1 - p.$1, 2) + pow(q.$2 - p.$2, 2));
        final steps = max(1, (length / 2).ceil());
        for (var s = 0; s < steps; s++) {
          final x = (
            p.$1 + (q.$1 - p.$1) * s / steps,
            p.$2 + (q.$2 - p.$2) * s / steps,
          );
          final close = to.any((o) {
            for (var j = 0; j < o.length; j++) {
              if (_distance(x, o[j], o[(j + 1) % o.length]) < 1) return true;
            }
            return false;
          });
          if (close) near.add(x);
        }
      }
    }
    return near.any(
      (x) => near.any((y) => (x.$1 - y.$1).abs() + (x.$2 - y.$2).abs() > 5),
    );
  }

  return along(one, two) || along(two, one);
}

String wktOf(Rings rings) =>
    'MULTIPOLYGON(${rings.map((r) {
      final closed = r.first == r.last ? r : [...r, r.first];
      return '((${closed.map((p) => '${p.lon.toStringAsFixed(7)} ${p.lat.toStringAsFixed(7)}').join(',')}))';
    }).join(',')})';

/// Where a point lands when pulled to a border: onto a corner when one is
/// within [reach] metres, else onto the nearest side. Null when nothing is.
GeoPoint? snapToBorders(GeoPoint p, Iterable<Rings> borders, double reach) {
  final flat = Flat(p);
  final at = flat.toMetres(p);
  _P? corner, side;
  var toCorner = reach, toSide = reach;
  for (final rings in borders) {
    for (final r in _metres(rings, flat)) {
      for (var i = 0; i < r.length; i++) {
        final a = r[i], b = r[(i + 1) % r.length];
        final far = _length(a, at);
        if (far <= toCorner) {
          corner = a;
          toCorner = far;
        }
        final on = _along(at, a, b);
        final foot = (a.$1 + (b.$1 - a.$1) * on, a.$2 + (b.$2 - a.$2) * on);
        final off = _length(foot, at);
        if (off <= toSide) {
          side = foot;
          toSide = off;
        }
      }
    }
  }
  final found = corner ?? side;
  return found == null ? null : flat.toGeo(found.$1, found.$2);
}

/// The corners of a border lying between two points pulled onto it, so that a
/// side of a drawing follows a bent border. Empty when they are not on the same
/// ring, or the way along it is much longer than the straight one.
List<GeoPoint> borderBetween(
  GeoPoint from,
  GeoPoint to,
  Iterable<Rings> borders, {
  double detour = 1.15,
}) {
  final flat = Flat(from);
  final a = flat.toMetres(from), b = flat.toMetres(to);
  final straight = _length(a, b);
  List<_P> best = const [];
  var shortest = straight * detour;
  for (final rings in borders) {
    for (final ring in _metres(rings, flat)) {
      final r = [...ring];
      if (r.length > 3 && r.first == r.last) r.removeLast();
      int? sideOf(_P p) {
        for (var i = 0; i < r.length; i++) {
          if (_distance(p, r[i], r[(i + 1) % r.length]) < 0.5) return i;
        }
        return null;
      }

      final i = sideOf(a), j = sideOf(b);
      if (i == null || j == null || i == j) continue;
      // both ways round the ring
      for (final forward in const [true, false]) {
        final way = <_P>[];
        // from the end of its side to the start of the other one
        var k = forward ? (i + 1) % r.length : i;
        final stop = forward ? j : (j + 1) % r.length;
        for (var n = 0; n < r.length; n++) {
          way.add(r[k]);
          if (k == stop) break;
          k = (k + (forward ? 1 : r.length - 1)) % r.length;
        }
        var length = 0.0;
        var last = a;
        for (final p in [...way, b]) {
          length += _length(last, p);
          last = p;
        }
        if (length <= shortest) {
          shortest = length;
          best = [
            for (final p in way)
              if (_length(p, a) > 0.5 && _length(p, b) > 0.5) p,
          ];
        }
      }
    }
  }
  return [for (final p in best) flat.toGeo(p.$1, p.$2)];
}

double _length(_P a, _P b) =>
    sqrt((a.$1 - b.$1) * (a.$1 - b.$1) + (a.$2 - b.$2) * (a.$2 - b.$2));

/// How far along ab the point nearest to p lies, from 0 to 1.
double _along(_P p, _P a, _P b) {
  final dx = b.$1 - a.$1, dy = b.$2 - a.$2;
  final len = dx * dx + dy * dy;
  return len == 0
      ? 0.0
      : (((p.$1 - a.$1) * dx + (p.$2 - a.$2) * dy) / len).clamp(0.0, 1.0);
}

/// How wide a shape is in metres when it is a long one, like most fields:
/// twice its area over the length of its border. Null for an empty shape.
double? typicalWidth(Rings shape) {
  if (shape.isEmpty || shape.first.isEmpty) return null;
  final flat = Flat(shape.first.first);
  var around = 0.0;
  for (final ring in shape) {
    for (var i = 0; i < ring.length; i++) {
      final (ax, ay) = flat.toMetres(ring[i]);
      final (bx, by) = flat.toMetres(ring[(i + 1) % ring.length]);
      around += sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by));
    }
  }
  return around == 0 ? null : 2 * areaOf(shape) / around;
}
