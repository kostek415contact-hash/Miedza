import 'dart:convert';

import '../../domain/fields/geo.dart';
import '../../domain/fields/land_class.dart';
import '../sync/updater.dart';

/// The question about the parcel under [point] to the national service that
/// gathers the registers of the counties.
Uri landRegisterQuery(GeoPoint point) {
  const half = 0.0005;
  return Uri.https(
    'integracja.gugik.gov.pl',
    '/cgi-bin/KrajowaIntegracjaEwidencjiGruntow',
    {
      'SERVICE': 'WMS',
      'REQUEST': 'GetFeatureInfo',
      'VERSION': '1.3.0',
      'LAYERS': 'dzialki',
      'QUERY_LAYERS': 'dzialki',
      'STYLES': '',
      'CRS': 'EPSG:4326',
      // WMS 1.3.0 puts the latitude first in this system
      'BBOX': [
        point.lat - half,
        point.lon - half,
        point.lat + half,
        point.lon + half,
      ].map((v) => v.toStringAsFixed(7)).join(','),
      'WIDTH': '101',
      'HEIGHT': '101',
      'I': '50',
      'J': '50',
      'INFO_FORMAT': 'text/html',
      'FORMAT': 'image/png',
    },
  );
}

/// The land classes of a parcel, empty when the register does not say. Throws
/// on a connection error.
Future<String> fetchLandClasses(String id, String outline) async {
  final point = pointInside(parseOutline(outline));
  if (point == null) return '';
  final bytes = await download(landRegisterQuery(point))
      .timeout(const Duration(seconds: 30));
  return parseLandClasses(utf8.decode(bytes, allowMalformed: true), id);
}
