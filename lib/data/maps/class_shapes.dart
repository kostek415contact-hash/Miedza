import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;

import '../../domain/fields/class_map.dart';
import '../../domain/fields/geo.dart';
import '../../domain/fields/models.dart';
import 'hedge.dart';
import '../sync/updater.dart';

/// Degrees to a pixel: the scale at which the written names were learnt.
const _step = 0.00000572;

/// The widest picture at the scale of the names.
const _most = 2048 * _step;

/// Ground around the parcel, up to about 400 m each way. A field of one class
/// runs over many parcels and its name is written only once, often far from
/// ours.
double _margin(double extent, double least, double most) =>
    ((_most - extent) / 2).clamp(least, most);

/// What of the earth is asked for, and how many pixels.
({GeoBox box, int width, int height}) classPicture(List<List<GeoPoint>> rings) {
  final lats = [for (final r in rings) ...r.map((p) => p.lat)];
  final lons = [for (final r in rings) ...r.map((p) => p.lon)];
  final west = lons.reduce(min), east = lons.reduce(max);
  final south = lats.reduce(min), north = lats.reduce(max);
  final x = _margin(east - west, 0.0015, 0.006);
  final y = _margin(north - south, 0.00075, 0.004);
  final box = (
    west: west - x,
    south: south - y,
    east: east + x,
    north: north + y,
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
