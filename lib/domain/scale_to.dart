/// Brings a rough drawing of a crop to its declared area by moving one side.
library;

import 'dart:math';

import 'cut.dart';
import 'geo.dart';

typedef _P = Point<double>;

double _toSegment(_P p, _P a, _P b) {
  final d = b - a;
  final length = d.x * d.x + d.y * d.y;
  final t = length == 0
      ? 0.0
      : (((p.x - a.x) * d.x + (p.y - a.y) * d.y) / length).clamp(0.0, 1.0);
  return p.distanceTo(_P(a.x + d.x * t, a.y + d.y * t));
}

/// The part of [ring] where [value] is not negative.
List<_P> _keep(List<_P> ring, double Function(_P) value) {
  final out = <_P>[];
  for (var i = 0; i < ring.length; i++) {
    final a = ring[i], b = ring[(i + 1) % ring.length];
    final va = value(a), vb = value(b);
    if (va >= 0) out.add(a);
    if ((va >= 0) != (vb >= 0)) out.add(a + (b - a) * (va / (va - vb)));
  }
  return out;
}

/// Moves the longest side of [ring] which does not run along a parcel border
/// until [measure] gives [target] square metres. A drawing lying on borders
/// all round keeps its longest side and is cut from the opposite one. Null
/// when that side cannot get there.
List<GeoPoint>? scaleTo(
  List<GeoPoint> ring,
  List<List<List<GeoPoint>>> parcels,
  double target,
  double Function(List<GeoPoint>) measure,
) {
  if (ring.length < 3 || target <= 0) return null;
  final flat = Flat(ring.first);
  _P metres(GeoPoint p) {
    final (x, y) = flat.toMetres(p);
    return _P(x, y);
  }

  List<GeoPoint> geo(List<_P> points) => [
    for (final p in points) flat.toGeo(p.x, p.y),
  ];
  final own = [for (final p in ring) metres(p)];
  final borders = [
    for (final parcel in parcels)
      for (final r in parcel)
        for (var i = 0; i + 1 < r.length; i++) (metres(r[i]), metres(r[i + 1])),
  ];
  bool onBorder(_P p) => borders.any((s) => _toSegment(p, s.$1, s.$2) < 3);
  int? free, any;
  var freeLength = 0.0, anyLength = 0.0;
  for (var i = 0; i < own.length; i++) {
    final a = own[i], b = own[(i + 1) % own.length];
    final length = a.distanceTo(b);
    if (length > anyLength) (any, anyLength) = (i, length);
    if (length > freeLength && !onBorder((a + b) * 0.5)) {
      (free, freeLength) = (i, length);
    }
  }
  final side = free ?? any;
  if (side == null) return null;
  final a = own[side], b = own[(side + 1) % own.length];
  final along = (b - a) * (1 / a.distanceTo(b));
  var inward = _P(-along.y, along.x);
  var turn = 0.0;
  for (var i = 0; i < own.length; i++) {
    final p = own[i], q = own[(i + 1) % own.length];
    turn += p.x * q.y - q.x * p.y;
  }
  if (turn < 0) inward = inward * -1;
  double depth(_P p) => (p.x - a.x) * inward.x + (p.y - a.y) * inward.y;
  final now = measure(ring);
  final deepest = own.map(depth).reduce(max);

  List<_P> moved(double by) {
    if (by < 0) {
      // the free side moves in, or the far one towards the kept side
      return free != null
          ? _keep(own, (p) => depth(p) + by)
          : _keep(own, (p) => deepest + by - depth(p));
    }
    return [
      for (final p in own)
        if (depth(p).abs() < 3) p - inward * by else p,
    ];
  }

  if ((now - target).abs() < 50) return ring;
  var low = now > target ? -deepest : 0.0;
  var high = now > target ? 0.0 : 500.0;
  if (now < target && (free == null || measure(geo(moved(high))) < target)) {
    return null;
  }
  for (var i = 0; i < 22; i++) {
    final by = (low + high) / 2;
    final points = moved(by);
    final area = points.length < 3 ? 0.0 : measure(geo(points));
    area > target ? high = by : low = by;
  }
  final result = moved((low + high) / 2);
  return result.length < 3 ? null : geo(result);
}
