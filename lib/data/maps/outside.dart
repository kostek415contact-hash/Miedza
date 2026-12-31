/// Asks IMGW, IUNG, GUGiK and Copernicus. What came back is kept on the
/// device, so that it can be read in the field. Every call is replaceable in
/// tests.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../domain/fields/geo.dart';
import '../../domain/fields/outside.dart';
import '../sync/updater.dart';

Future<String> _text(Uri uri) async => utf8.decode(await download(uri));

Future<String> Function() fetchWarnings = () =>
    _text(Uri.parse('https://danepubliczne.imgw.pl/api/data/warningsmeteo'));

Uri droughtPage(int year, String commune) =>
    Uri.parse('https://susza.iung.pulawy.pl/wykazy/$year,$commune/');

Future<String> Function(int year, String commune) fetchDrought = (
  year,
  commune,
) => _text(droughtPage(year, commune));

/// The terrain service takes the northing first.
Future<String> Function(List<({double east, double north})> points)
fetchHeights = (points) => _text(
  Uri.https('services.gugik.gov.pl', '/nmt/', {
    'request': 'GetHByPointList',
    'list': [
      for (final p in points)
        '${p.north.toStringAsFixed(1)} ${p.east.toStringAsFixed(1)}',
    ].join(','),
  }),
);

/// The slope of a parcel in percent, or null when it is too small for the grid
/// or the service knows no heights there.
Future<({double mean, double max, double low, double high})?> parcelSlope(
  List<List<GeoPoint>> rings,
) async {
  final (points, step) = slopeGrid(rings);
  if (points.length < 4) return null;
  final asked = [for (final p in points) toPuwg1992(p.at)];
  final heights = parseHeights(await fetchHeights(asked));
  final grid = <(int, int), double>{};
  for (var i = 0; i < points.length; i++) {
    final h =
        heights['${asked[i].north.round()} ${asked[i].east.round()}'] ??
        heights['${asked[i].east.round()} ${asked[i].north.round()}'];
    // the service answers 0 where it has no model
    if (h != null && h != 0) grid[(points[i].col, points[i].row)] = h;
  }
  return slopes(grid, step);
}

Future<(int, Uint8List)> _post(
  Uri uri,
  String type,
  String body, [
  String? token,
]) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.postUrl(uri);
    request.headers.set(HttpHeaders.contentTypeHeader, type);
    if (token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    request.add(utf8.encode(body));
    final response = await request.close().timeout(const Duration(seconds: 60));
    final bytes = BytesBuilder();
    await for (final part in response.timeout(const Duration(seconds: 60))) {
      bytes.add(part);
    }
    return (response.statusCode, bytes.takeBytes());
  } finally {
    client.close(force: true);
  }
}

/// Replaceable in tests.
Future<(int, Uint8List)> Function(Uri, String, String, [String?]) postRequest =
    _post;

/// A token of the user's own OAuth client of the Copernicus Data Space.
Future<String> copernicusToken(String id, String secret) async {
  final (status, bytes) = await postRequest(
    Uri.parse(
      'https://identity.dataspace.copernicus.eu/auth/realms/CDSE/protocol/openid-connect/token',
    ),
    'application/x-www-form-urlencoded',
    Uri(
      queryParameters: {
        'grant_type': 'client_credentials',
        'client_id': id,
        'client_secret': secret,
      },
    ).query,
  );
  if (status != 200) throw HttpStatusException(status);
  return (jsonDecode(utf8.decode(bytes)) as Map)['access_token'] as String;
}

/// The newest clear picture of a parcel, with the day it was taken and the
/// share of cloud over that stretch of country. Null when there is none.
Future<({Uint8List picture, DateTime day, int cloud})?> ndviPicture(
  List<List<GeoPoint>> rings,
  DateTime today,
  String token,
) async {
  Future<Uint8List> ask(String path, Map<String, Object?> body) async {
    final (status, bytes) = await postRequest(
      Uri.parse('https://sh.dataspace.copernicus.eu/api/v1/$path'),
      'application/json',
      jsonEncode(body),
      token,
    );
    if (status != 200) throw HttpStatusException(status);
    return bytes;
  }

  final best = bestPicture(
    utf8.decode(await ask('catalog/1.0.0/search', ndviSearch(rings, today))),
  );
  if (best == null) return null;
  return (
    picture: await ask('process', ndviRequest(rings, best.day)),
    day: best.day,
    cloud: best.cloud,
  );
}
