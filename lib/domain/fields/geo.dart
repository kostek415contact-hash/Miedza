/// Parcel outlines in WGS84, as ULDK gives them.
library;

import 'dart:math';

typedef GeoPoint = ({double lat, double lon});

/// The rings of a POLYGON or MULTIPOLYGON in WKT; holes are rings too.
List<List<GeoPoint>> parseOutline(String wkt) {
  if (!wkt.contains('POLYGON')) return const [];
  final rings = <List<GeoPoint>>[];
  for (final ring in RegExp(r'\(([^()]+)\)').allMatches(wkt)) {
    final points = <GeoPoint>[];
    for (final pair in ring[1]!.split(',')) {
      final n = pair.trim().split(RegExp(r'\s+'));
      if (n.length < 2) return const [];
      var a = double.tryParse(n[0]), b = double.tryParse(n[1]);
      if (a == null || b == null) return const [];
      // in Poland the longitude is below 30 and the latitude above it
      if (a > 30) (a, b) = (b, a);
      if (b.abs() > 90 || a.abs() > 180) return const [];
      points.add((lat: b, lon: a));
    }
    if (points.length >= 3) rings.add(points);
  }
  return rings;
}

/// Rings as WKT, every one a polygon of its own; empty for none.
String outlineText(List<List<GeoPoint>> rings) => rings.isEmpty
    ? ''
    : 'MULTIPOLYGON(${[
        for (final ring in rings) '((${[
            for (final p in [...ring, ring.first]) '${p.lon.toStringAsFixed(7)} ${p.lat.toStringAsFixed(7)}',
          ].join(',')}))',
      ].join(',')})';

/// Even-odd rule, so that a point in a hole is outside.
bool insideOutline(GeoPoint p, List<List<GeoPoint>> rings) {
  var inside = false;
  for (final ring in rings) {
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final a = ring[i], b = ring[j];
      if ((a.lat > p.lat) != (b.lat > p.lat) &&
          p.lon < (b.lon - a.lon) * (p.lat - a.lat) / (b.lat - a.lat) + a.lon) {
        inside = !inside;
      }
    }
  }
  return inside;
}

/// A point inside [rings] for a name, as far [down] from the northern end as
/// asked (0 to 1): the middle of the widest stretch there. A slanted parcel is
/// narrow at its tip, so the point moves down until there is room.
GeoPoint pointWithin(List<List<GeoPoint>> rings, {double down = 0.5}) {
  final lats = [for (final r in rings) ...r.map((p) => p.lat)];
  final north = lats.reduce(max), south = lats.reduce(min);
  ({double width, GeoPoint middle}) stretch(double lat) {
    final crossings = <double>[
      for (final ring in rings)
        for (var i = 0, j = ring.length - 1; i < ring.length; j = i++)
          if ((ring[i].lat > lat) != (ring[j].lat > lat))
            ring[i].lon +
                (ring[j].lon - ring[i].lon) *
                    (lat - ring[i].lat) /
                    (ring[j].lat - ring[i].lat),
    ]..sort();
    var best = (width: -1.0, middle: rings.first.first);
    for (var i = 0; i + 1 < crossings.length; i += 2) {
      final width = crossings[i + 1] - crossings[i];
      if (width > best.width) {
        best = (
          width: width,
          middle: (lat: lat, lon: (crossings[i] + crossings[i + 1]) / 2),
        );
      }
    }
    return best;
  }

  const lines = 50;
  final all = [
    for (var i = 0; i < lines; i++)
      stretch(north - (north - south) * (i + 0.5) / lines),
  ];
  final widest = all.map((s) => s.width).reduce(max);
  for (var i = (down * lines).floor().clamp(0, lines - 1); i < lines; i++) {
    if (all[i].width >= widest * 0.6) return all[i].middle;
  }
  return all.reduce((a, b) => a.width >= b.width ? a : b).middle;
}

/// The rectangle shown on a canvas of [width] by [height], holding all
/// [points] with a margin, without distorting shapes.
class MapView {
  MapView(Iterable<GeoPoint> points, this.width, this.height) {
    var south = 90.0, north = -90.0, west = 180.0, east = -180.0;
    for (final p in points) {
      south = min(south, p.lat);
      north = max(north, p.lat);
      west = min(west, p.lon);
      east = max(east, p.lon);
    }
    final midLat = (south + north) / 2, midLon = (west + east) / 2;
    final k = cos(midLat * pi / 180);
    // degrees of latitude per pixel; at least about 200 m across
    final scale = max(
      max((east - west) * k / width, (north - south) / height) * 1.15,
      0.002 / min(width, height),
    );
    this.south = midLat - scale * height / 2;
    this.north = midLat + scale * height / 2;
    this.west = midLon - scale * width / 2 / k;
    this.east = midLon + scale * width / 2 / k;
  }

  MapView._(
    this.width,
    this.height,
    this.south,
    this.north,
    this.west,
    this.east,
  );

  /// The same canvas showing a part [times] smaller around [centre].
  MapView zoomed(double times, GeoPoint centre) {
    final h = (north - south) / times / 2, w = (east - west) / times / 2;
    return MapView._(
      width,
      height,
      centre.lat - h,
      centre.lat + h,
      centre.lon - w,
      centre.lon + w,
    );
  }

  GeoPoint get centre => (lat: (south + north) / 2, lon: (west + east) / 2);

  final double width, height;
  late final double south, north, west, east;

  (double, double) toCanvas(GeoPoint p) => (
    (p.lon - west) / (east - west) * width,
    (north - p.lat) / (north - south) * height,
  );

  GeoPoint fromCanvas(double x, double y) => (
    lat: north - y / height * (north - south),
    lon: west + x / width * (east - west),
  );

  Uri ortho(int pixels) => orthoUri(
    south,
    west,
    north,
    east,
    pixels,
    (pixels * height / width).round(),
  );
}

/// The orthophoto of GUGiK for exactly one rectangle. Written out by hand:
/// [Uri.https] drops the "=" of an empty value, and the service then says that
/// STYLES is missing.
Uri orthoUri(
  double south,
  double west,
  double north,
  double east,
  int width,
  int height,
) => Uri.parse(
  'https://mapy.geoportal.gov.pl'
  '/wss/service/PZGIK/ORTO/WMS/StandardResolution'
  '?SERVICE=WMS&VERSION=1.1.1&REQUEST=GetMap&LAYERS=Raster&STYLES='
  '&SRS=EPSG:4326&BBOX=$west,$south,$east,$north'
  '&WIDTH=$width&HEIGHT=$height'
  '&FORMAT=image/jpeg',
);
