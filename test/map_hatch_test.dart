import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/geo.dart';
import 'package:miedza/domain/map_hatch.dart';
import 'package:miedza/domain/map_trace.dart';
import 'package:miedza/domain/shapes.dart';

const width = 300, height = 300;

/// A noisy picture with a hatched square from 60 to 180, and furrows lying the
/// same way but unevenly spaced.
Uint8List picture({bool hatching = true}) {
  final random = Random(1);
  final bytes = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      var v = 90 + random.nextInt(8);
      final square = x >= 60 && x < 180 && y >= 60 && y < 180;
      if (hatching && square && (x - y) % 16 < 2) v += 70;
      // furrows below the square
      if (y > 220 && [0, 7, 29, 38, 61].contains((x - y + 600) % 67)) v += 70;
      bytes.fillRange((y * width + x) * 4, (y * width + x) * 4 + 3, v);
    }
  }
  return bytes;
}

void main() {
  test('marks the hatched ground and not the furrows', () {
    final mask = hatched(picture(), width, height);
    var inside = 0, outside = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (mask[y * width + x] == 0) continue;
        x >= 52 && x < 188 && y >= 52 && y < 188 ? inside++ : outside++;
      }
    }
    expect(inside, greaterThan(120 * 120 * 0.9));
    expect(outside, lessThan(200));
    expect(
      hatched(picture(hatching: false), width, height).every((v) => v == 0),
      isTrue,
    );
  });

  test('keeps to the parcel and gives it on the ground', () {
    // half a metre to the pixel
    const lat = 52.0, lon = 17.0;
    final east = 0.5 / (111320 * cos(lat * pi / 180)), north = 0.5 / 111320;
    GeoPoint toGeo(Point<double> p) =>
        (lat: lat - p.y * north, lon: lon + p.x * east);
    Point<double> toPixel(GeoPoint g) =>
        Point((g.lon - lon) / east, (lat - g.lat) / north);
    // the western half of the picture is the parcel
    final parcel = [
      [
        for (final (x, y) in [(0, 0), (120, 0), (120, 299), (0, 299)])
          toGeo(Point(x.toDouble(), y.toDouble())),
      ],
    ];
    final ground = excludedGround(
      picture(),
      width,
      height,
      SheetFit(toGeo, toPixel, 0.5),
      parcel,
    );
    expect(ground, hasLength(1));
    // 60 by 120 pixels, 1800 square metres
    expect(areaOf(ground), closeTo(1800, 200));
    for (final p in ground.single) {
      expect(toPixel(p).x, lessThan(122));
    }
    final back = parseOutline(outlineText(ground));
    expect(back.single, hasLength(ground.single.length + 1));
  });
}
