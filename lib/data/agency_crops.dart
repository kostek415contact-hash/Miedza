import 'dart:convert';
import 'dart:math';

import '../domain/declared_crops.dart';
import '../domain/geo.dart';
import 'updater.dart';

/// The first year of declarations the agency publishes.
const firstAgencyYear = 2025;

/// The usual address of the service; "{year}" stands for the year.
const agencyDefaultAddress =
    'https://geoportal-w2.arimr.gov.pl/geoserver/gsa_public/uprawy_{year}/wfs'
    '?typeNames=gsa_public:uprawy_rolne_{year}';

/// Whether an address typed by hand can be asked at all.
bool usableAgencyAddress(String address) {
  final uri = Uri.tryParse(address.replaceAll('{year}', '2000'));
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.queryParameters.containsKey('typeNames');
}

/// The question about the crops declared in [year] around [outline]. The
/// question is asked in degrees, the answer in EPSG:2180: in degrees the
/// service rounds to about ten metres.
Uri agencyCropsQuery(
  List<List<GeoPoint>> outline,
  int year, [
  String address = '',
]) {
  final base = Uri.parse(
    (address.isEmpty ? agencyDefaultAddress : address).replaceAll(
      '{year}',
      '$year',
    ),
  );
  final points = outline.expand((r) => r).toList();
  double edge(
    double Function(GeoPoint) of,
    double Function(double, double) f,
  ) => points.map(of).reduce(f);
  return base.replace(
    queryParameters: {
      ...base.queryParameters,
      'service': 'WFS',
      'version': '2.0.0',
      'request': 'GetFeature',
      'count': '500',
      'outputFormat': 'application/json',
      'srsName': 'urn:ogc:def:crs:EPSG::2180',
      'bbox':
          '${[edge((p) => p.lon, min), edge((p) => p.lat, min), edge((p) => p.lon, max), edge((p) => p.lat, max)].map((v) => v.toStringAsFixed(6)).join(',')},EPSG:4326',
    },
  );
}

/// The crops declared in [year] around the parcels of [outlines], each once.
/// Throws on a connection error or an answer which is not the data.
Future<List<AgencyCrop>> fetchAgencyCrops(
  List<String> outlines,
  int year, [
  String address = '',
]) async {
  final found = <String, AgencyCrop>{};
  for (final outline in outlines) {
    final rings = parseOutline(outline);
    if (rings.isEmpty) continue;
    final bytes = await download(agencyCropsQuery(rings, year, address))
        .timeout(const Duration(seconds: 60));
    for (final crop in readAgencyCrops(utf8.decode(bytes))) {
      found[crop.id] = crop;
    }
  }
  return found.values.toList();
}
