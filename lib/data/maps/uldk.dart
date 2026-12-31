import 'dart:convert';

import '../../domain/fields/geo.dart';
import '../../domain/fields/models.dart';
import '../sync/updater.dart';

/// A parcel as described by ULDK, the public parcel service of GUGiK.
class UldkParcel {
  const UldkParcel({
    required this.id,
    required this.precinct,
    required this.commune,
    required this.number,
    this.mapArea,
  });

  final String id;
  final String precinct;
  final String commune;
  final String number;

  /// Area of the outline on the map. It can differ from the registered area.
  final Ares? mapArea;
}

/// Reads the answer: a status line, then the values separated by `|` in the
/// order teryt, region, commune, parcel, geom_wkt. Null when nothing was found.
UldkParcel? parseUldk(String body) {
  final lines = const LineSplitter().convert(body.trim());
  if (lines.length < 2 || lines.first.trim() != '0') return null;
  final f = lines[1].split('|');
  if (f.length < 5) return null;
  return UldkParcel(
    id: f[0],
    precinct: f[1],
    commune: f[2],
    number: f[3],
    mapArea: areaFromWkt(f[4]),
  );
}

/// Area of a POLYGON or MULTIPOLYGON in metres (EPSG:2180), holes excluded.
Ares? areaFromWkt(String wkt) {
  if (!wkt.contains('POLYGON')) return null;
  var total = 0.0;
  // a ring is the innermost pair of brackets; the first ring of a polygon is
  // its outline, the following ones are holes
  for (final ring in RegExp(r'\(([^()]+)\)').allMatches(wkt)) {
    final points = [
      for (final pair in ring[1]!.split(','))
        pair.trim().split(RegExp(r'\s+')).map(double.parse).toList(),
    ];
    var sum = 0.0;
    for (var i = 0; i < points.length; i++) {
      final a = points[i], b = points[(i + 1) % points.length];
      // relative to the first point, to keep precision
      sum +=
          (a[0] - points[0][0]) * (b[1] - points[0][1]) -
          (b[0] - points[0][0]) * (a[1] - points[0][1]);
    }
    // a hole follows "),(", the outline of a polygon follows "(("
    final hole = wkt.substring(0, ring.start).trimRight().endsWith(',');
    total += hole ? -sum.abs() / 2 : sum.abs() / 2;
  }
  final ares = (total / 100).round();
  return ares > 0 ? ares : null;
}

/// Asks ULDK about one parcel. Throws on a connection error.
Future<UldkParcel?> fetchParcel(String id) async {
  final uri = Uri.https('uldk.gugik.gov.pl', '/', {
    'request': 'GetParcelById',
    'id': id,
    'result': 'teryt,region,commune,parcel,geom_wkt',
  });
  return parseUldk(utf8.decode(await download(uri)));
}

/// The border of a parcel in WGS84, null when there is none. Throws on a
/// connection error.
Future<String?> fetchOutline(String id) async {
  final uri = Uri.https('uldk.gugik.gov.pl', '/', {
    'request': 'GetParcelById',
    'id': id,
    'result': 'geom_wkt',
    'srid': '4326',
  });
  return parseUldkOutline(utf8.decode(await download(uri)));
}

String? parseUldkOutline(String body) {
  final lines = const LineSplitter().convert(body.trim());
  if (lines.length < 2 || lines.first.trim() != '0') return null;
  final wkt = lines[1].trim();
  return parseOutline(wkt).isEmpty ? null : wkt;
}
