import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../domain/declared_crops.dart';
import '../domain/geo.dart';
import '../domain/shapes.dart';
import '../domain/models.dart';
import '../version.dart';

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
    final bytes = await _ask(agencyCropsQuery(rings, year, address));
    for (final crop in readAgencyCrops(utf8.decode(bytes))) {
      found[crop.id] = crop;
    }
  }
  return found.values.toList();
}

/// The service of the agency can take over a minute to answer.
const _patience = Duration(seconds: 150);

/// One plain request, asked once more after a broken connection. The error of
/// the second attempt reaches the caller, to be shown as it is.
Future<List<int>> _ask(Uri uri) async {
  try {
    return await _get(uri);
  } on IOException {
    return _get(uri);
  }
}

Future<List<int>> _get(Uri uri) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..autoUncompress = false;
  try {
    Future<List<int>> answer() async {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.userAgentHeader, 'Miedza/$appVersion');
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final bytes = [await for (final part in response) ...part];
      // packed all the same: really packed data starts with this signature
      return bytes.length > 1 && bytes[0] == 31 && bytes[1] == 139
          ? gzip.decode(bytes)
          : bytes;
    }

    return await answer().timeout(_patience);
  } finally {
    client.close(force: true);
  }
}

/// The largest area of each parcel which can be farmed, by cadastral id, from
/// the reference data of the agency.
Uri eligibleQuery(List<List<GeoPoint>> outline) => agencyCropsQuery(
  outline,
  0,
  'https://geoportal-w1.arimr.gov.pl/geoserver/lpis_public/mko_jpo/wfs'
  '?typeNames=lpis_public:mko_jpo',
);

Future<Map<String, (Ares, Rings)>> fetchEligible(List<String> outlines) async {
  final found = <String, (String, double, Rings)>{};
  for (final outline in outlines) {
    final rings = parseOutline(outline);
    if (rings.isEmpty) continue;
    final bytes = await _ask(eligibleQuery(rings));
    found.addAll(readEligible(utf8.decode(bytes)));
  }
  final metres = <String, double>{};
  final shapes = <String, Rings>{};
  for (final (parcel, area, rings) in found.values) {
    metres[parcel] = (metres[parcel] ?? 0) + area;
    shapes.putIfAbsent(parcel, () => []).addAll(rings);
  }
  return {
    for (final e in metres.entries)
      e.key: ((e.value / 100).round(), shapes[e.key]!),
  };
}
