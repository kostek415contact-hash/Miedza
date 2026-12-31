/// Borders and guidance lines as KML, which AgOpenWeb, AgOpenGPS and RTK
/// receivers read.
library;

import 'dart:math';

import '../fields/geo.dart';

String _escape(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

String _points(List<GeoPoint> points) => [
  for (final p in points)
    '${p.lon.toStringAsFixed(7)},${p.lat.toStringAsFixed(7)},0',
].join(' ');

String _document(Iterable<String> marks) =>
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<kml xmlns="http://www.opengis.net/kml/2.2">\n<Document>\n'
    '${marks.join('\n')}\n</Document>\n</kml>\n';

/// One parcel as a polygon; further rings are holes in the first.
String borderKml(String name, List<List<GeoPoint>> rings) {
  String boundary(String tag, List<GeoPoint> ring) =>
      '<$tag><LinearRing><coordinates>${_points([...ring, ring.first])}'
      '</coordinates></LinearRing></$tag>';
  return _document([
    '<Placemark><name>${_escape(name)}</name><Polygon>'
        '${boundary('outerBoundaryIs', rings.first)}'
        '${[for (final r in rings.skip(1)) boundary('innerBoundaryIs', r)].join()}'
        '</Polygon></Placemark>',
  ]);
}

/// The A and B of a line along the longest side of a parcel, the usual first
/// guidance line.
(GeoPoint, GeoPoint)? longestSide(List<GeoPoint> ring) {
  if (ring.length < 3) return null;
  final shrink = cos(ring.first.lat * pi / 180);
  (GeoPoint, GeoPoint)? best;
  var length = 0.0;
  for (var i = 0; i < ring.length; i++) {
    final a = ring[i], b = ring[(i + 1) % ring.length];
    final x = (b.lon - a.lon) * shrink, y = b.lat - a.lat;
    if (x * x + y * y > length) {
      length = x * x + y * y;
      best = (a, b);
    }
  }
  return best;
}

String linesKml(List<(String, (GeoPoint, GeoPoint))> lines) => _document([
  for (final (name, (a, b)) in lines)
    '<Placemark><name>${_escape(name)}</name><LineString><coordinates>'
        '${_points([a, b])}</coordinates></LineString></Placemark>',
]);
