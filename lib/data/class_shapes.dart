import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;

import '../domain/class_map.dart';
import '../domain/geo.dart';
import '../domain/models.dart';
import 'hedge.dart';
import 'updater.dart';

/// Degrees to a pixel: the scale at which the written names were learnt.
const _step = 0.00000572;

/// Ground around the parcel, so that the names of its fields are in sight.
const _margin = 0.0015;

/// What of the earth is asked for, and how many pixels.
({GeoBox box, int width, int height}) classPicture(List<List<GeoPoint>> rings) {
  final lats = [for (final r in rings) ...r.map((p) => p.lat)];
  final lons = [for (final r in rings) ...r.map((p) => p.lon)];
  final box = (
    west: lons.reduce(min) - _margin,
    south: lats.reduce(min) - _margin / 2,
    east: lons.reduce(max) + _margin,
    north: lats.reduce(max) + _margin / 2,
  );
  final wide = box.east - box.west, high = box.north - box.south;
  final step = max(_step, max(wide, high) / 2048);
  return (
    box: box,
    width: (wide / step).round(),
    height: (high / step).round(),
  );
}

Uri classPictureUri(GeoBox box, int width, int height) => Uri.https(
  'integracja.gugik.gov.pl',
  '/cgi-bin/KrajowaIntegracjaEwidencjiGruntow',
  {
    'SERVICE': 'WMS',
    'VERSION': '1.1.1',
    'REQUEST': 'GetMap',
    'LAYERS': 'kontury',
    'STYLES': '',
    'SRS': 'EPSG:4326',
    'BBOX': '${box.west},${box.south},${box.east},${box.north}',
    'WIDTH': '$width',
    'HEIGHT': '$height',
    'FORMAT': 'image/png',
    'TRANSPARENT': 'TRUE',
  },
);

/// The fields of the land classes of [parcel] as text to keep, read off the
/// picture of the register. Empty without a border; throws when the picture
/// cannot be had.
Future<String> fetchClassMap(
  Parcel parcel, {
  Future<List<int>> Function(Uri uri) fetch = download,
}) async {
  final rings = parseOutline(parcel.outline);
  if (rings.isEmpty) return '';
  final ask = classPicture(rings);
  final uri = classPictureUri(ask.box, ask.width, ask.height);
  final bytes = await hedged(() => fetch(uri))
      .timeout(const Duration(seconds: 60));
  final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes));
  final image = (await codec.getNextFrame()).image;
  final rgba = (await image.toByteData())!.buffer.asUint8List();
  final solid = Uint8List(image.width * image.height);
  for (var i = 0; i < solid.length; i++) {
    solid[i] = rgba[i * 4 + 3];
  }
  final width = image.width, height = image.height;
  image.dispose();
  final pieces = await compute(_split, (solid, width, height, ask.box, rings));
  return classMapText(shapesOf(pieces, parcel.area));
}

List<ClassPiece> _split(
  (Uint8List, int, int, GeoBox, List<List<GeoPoint>>) work,
) {
  final (solid, width, height, box, rings) = work;
  return splitByLines(solid, width, height, box, rings);
}
