/// A rectangle cut out of one or several parcels, as an agricultural parcel is
/// drawn in eWniosekPlus. The cadastral parcels stay as they are.
library;

import 'dart:math';

import 'geo.dart';
import 'models.dart';

/// The smallest piece of an agricultural parcel on one cadastral parcel which
/// eWniosekPlus accepts, and the smallest agricultural parcel paid for.
const minPiece = 1, minField = 10;

typedef _Point = (double, double);

/// Metres east and north of a point, good enough over the size of a field.
class Flat {
  Flat(this.origin) : _east = 111320 * cos(origin.lat * pi / 180);

  final GeoPoint origin;
  final double _east;
  static const _north = 111132.0;

  (double, double) toMetres(GeoPoint p) =>
      ((p.lon - origin.lon) * _east, (p.lat - origin.lat) * _north);

  GeoPoint toGeo(double x, double y) =>
      (lat: origin.lat + y / _north, lon: origin.lon + x / _east);
}

/// The corners of a rectangle turned by [angle] degrees around [centre].
List<GeoPoint> rectangle(
  GeoPoint centre,
  double width,
  double length, [
  double angle = 0,
]) {
  final flat = Flat(centre);
  final a = angle * pi / 180;
  return [
    for (final (x, y) in const [(-1, -1), (1, -1), (1, 1), (-1, 1)])
      flat.toGeo(
        x * width / 2 * cos(a) - y * length / 2 * sin(a),
        x * width / 2 * sin(a) + y * length / 2 * cos(a),
      ),
  ];
}

double _area(List<_Point> ring) {
  var sum = 0.0;
  for (var i = 0; i < ring.length; i++) {
    final a = ring[i], b = ring[(i + 1) % ring.length];
    sum += a.$1 * b.$2 - b.$1 * a.$2;
  }
  return sum / 2;
}

/// Sutherland–Hodgman: what of [ring] lies inside the convex [clip], which
/// goes counterclockwise.
List<_Point> _clip(List<_Point> ring, List<_Point> clip) {
  var out = ring;
  for (var i = 0; i < clip.length && out.isNotEmpty; i++) {
    final a = clip[i], b = clip[(i + 1) % clip.length];
    double side(_Point p) =>
        (b.$1 - a.$1) * (p.$2 - a.$2) - (b.$2 - a.$2) * (p.$1 - a.$1);
    final input = out;
    out = [];
    for (var j = 0; j < input.length; j++) {
      final p = input[j], q = input[(j + 1) % input.length];
      final sp = side(p), sq = side(q);
      if (sp >= 0) out.add(p);
      if ((sp >= 0) != (sq >= 0)) {
        final f = sp / (sp - sq);
        out.add((p.$1 + (q.$1 - p.$1) * f, p.$2 + (q.$2 - p.$2) * f));
      }
    }
  }
  return out;
}

/// Square metres of the parcel inside the rectangle; holes are left out.
double overlap(List<GeoPoint> rect, List<List<GeoPoint>> rings) {
  if (rect.isEmpty) return 0;
  final flat = Flat(rect.first);
  var clip = [for (final p in rect) flat.toMetres(p)];
  if (_area(clip) < 0) clip = clip.reversed.toList();
  var sum = 0.0;
  for (final ring in rings) {
    final holes = rings
        .where((o) => !identical(o, ring) && insideOutline(ring.first, [o]))
        .length;
    final part = _area(_clip([for (final p in ring) flat.toMetres(p)], clip))
        .abs();
    sum += holes.isOdd ? -part : part;
  }
  return sum;
}

/// What the rectangle takes from every parcel, in ares.
List<CropPart> cutParts(List<GeoPoint> rect, Iterable<Parcel> parcels) => [
  for (final p in parcels)
    if (min((overlap(rect, parseOutline(p.outline)) / 100).round(), p.area)
        case final ares when ares >= minPiece)
      CropPart(p.id, ares),
];

String shapeOf(List<GeoPoint> rect) =>
    'POLYGON((${[...rect, rect.first].map((p) => '${p.lon.toStringAsFixed(7)} ${p.lat.toStringAsFixed(7)}').join(',')}))';

/// The crops which have to give up land so that [cut] fits on its parcels:
/// main crops of the same season, the largest first. A crop never loses its
/// last piece.
List<Crop> makeRoom(Crop cut, List<Parcel> parcels, List<Crop> crops) {
  final changed = <String, Crop>{};
  for (final piece in cut.parts) {
    final parcel = parcels.firstWhere((p) => p.id == piece.parcelId);
    final mine = [
      for (final c in crops)
        if (c.season == cut.season &&
            c.kind == CropKind.main &&
            !c.ended &&
            c.areaOn(parcel.id) > 0)
          c,
    ]..sort((a, b) => b.areaOn(parcel.id).compareTo(a.areaOn(parcel.id)));
    var over =
        mine.fold(0, (sum, c) => sum + c.areaOn(parcel.id)) +
        piece.area -
        parcel.usable;
    for (final old in mine) {
      if (over <= 0) break;
      final c = changed[old.id] ?? old;
      final has = c.areaOn(parcel.id);
      final take = min(over, has);
      final parts = [
        for (final p in c.parts)
          if (p.parcelId != parcel.id)
            p
          else if (has > take)
            CropPart(parcel.id, has - take),
      ];
      if (parts.isEmpty) continue;
      // a piece from the middle leaves a hole; otherwise the old drawing is
      // no longer true
      final rings = parseOutline(c.shape);
      final hole = parseOutline(cut.shape);
      final middle =
          hole.isNotEmpty && hole.first.every((p) => insideOutline(p, rings));
      changed[c.id] = Crop.fromJson(c.id, {
        ...c.withParts(parts).toJson(),
        'shape': middle
            ? 'MULTIPOLYGON(${[...rings, ...hole].map((r) => '((${r.map((p) => '${p.lon} ${p.lat}').join(',')}))').join(',')})'
            : '',
      });
      over -= take;
    }
  }
  return changed.values.toList();
}
