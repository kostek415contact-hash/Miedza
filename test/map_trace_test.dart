import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/cut.dart';
import 'package:miedza/domain/geo.dart';
import 'package:miedza/domain/map_trace.dart';
import 'package:miedza/domain/shapes.dart';

const width = 900, height = 1190;

/// The side of a pixel of the made-up map, in metres.
const metres = 0.5;

typedef P = Point<double>;

List<P> ring(List<(int, int)> corners) => [
  for (final (x, y) in corners) P(x.toDouble(), y.toDouble()),
];

// A leaning parcel with two wide crops and a strip 7 m wide between them,
// which ends part of the way down.
final wideA = ring([(300, 100), (400, 100), (250, 1000), (150, 1000)]);
final strip = ring([(400, 100), (414, 100), (364, 400), (350, 400)]);
final wideB = ring([
  (414, 100),
  (520, 100),
  (370, 1000),
  (250, 1000),
  (350, 400),
  (364, 400),
]);
final parcel = ring([(300, 100), (520, 100), (370, 1000), (150, 1000)]);

/// A map as the application draws it: an aerial photograph, the declared crops
/// tinted blue, their borders thin dark blue lines.
Uint8List picture({bool letters = true, bool tree = true, bool patch = true}) {
  final random = Random(7);
  final out = Uint8List(width * height * 4);
  void put(int x, int y, int r, int g, int b) {
    if (x < 0 || y < 0 || x >= width || y >= height) return;
    final i = (y * width + x) * 4;
    out[i] = b;
    out[i + 1] = g;
    out[i + 2] = r;
    out[i + 3] = 255;
  }

  bool within(P p, List<P> r) {
    var inside = false;
    for (var i = 0, j = r.length - 1; i < r.length; j = i++) {
      if ((r[i].y > p.y) != (r[j].y > p.y) &&
          p.x <
              (r[j].x - r[i].x) * (p.y - r[i].y) / (r[j].y - r[i].y) + r[i].x) {
        inside = !inside;
      }
    }
    return inside;
  }

  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final noise = random.nextInt(14);
      final tinted = within(P(x.toDouble(), y.toDouble()), parcel);
      tinted
          ? put(x, y, 90 + noise, 112 + noise, 122 + noise)
          : put(x, y, 130 + noise, 125 + noise, 100 + noise);
    }
  }
  void disc(int cx, int cy, int radius, int r, int g, int b) {
    for (var y = -radius; y <= radius; y++) {
      for (var x = -radius; x <= radius; x++) {
        if (x * x + y * y <= radius * radius) put(cx + x, cy + y, r, g, b);
      }
    }
  }

  // the shadow of a tree on the border, and a dark patch within a field
  if (tree) disc(358, 940, 16, 70, 82, 108);
  if (patch) disc(300, 500, 12, 30, 45, 80);
  for (final r in [wideA, strip, wideB]) {
    for (var i = 0; i < r.length; i++) {
      final a = r[i], b = r[(i + 1) % r.length];
      final steps = (a.distanceTo(b) * 2).ceil();
      for (var k = 0; k <= steps; k++) {
        final p = a + (b - a) * (k / steps);
        for (final (dx, dy) in const [(0, 0), (1, 0), (0, 1)]) {
          put(p.x.round() + dx, p.y.round() + dy, 22, 40, 78);
        }
      }
    }
  }
  // white writing across the lines
  if (letters) {
    for (var x = 340; x < 440; x += 6) {
      for (var y = 244; y < 256; y++) {
        for (var u = 0; u < 4; u++) {
          put(x + u, y, 245, 245, 245);
        }
      }
    }
  }
  return out;
}

const corner = (lat: 52.0, lon: 17.0);
final flat = Flat(corner);
GeoPoint geo(P p) => flat.toGeo(p.x * metres, -p.y * metres);
List<GeoPoint> geoRing(List<P> r) => [for (final p in r) geo(p)];

/// How far the worst corner of [truth] is from the outline [found].
double missed(List<P> truth, List<P> found) {
  double toSide(P p, P a, P b) {
    final d = b - a;
    final length = d.x * d.x + d.y * d.y;
    final t = length == 0
        ? 0.0
        : (((p.x - a.x) * d.x + (p.y - a.y) * d.y) / length).clamp(0.0, 1.0);
    return p.distanceTo(a + d * t);
  }

  double from(List<P> points, List<P> outline) => [
    for (final p in points)
      [
        for (var i = 0; i < outline.length; i++)
          toSide(p, outline[i], outline[(i + 1) % outline.length]),
      ].reduce(min),
  ].reduce(max);

  // both ways: no corner is lost and none is made up
  return max(from(truth, found), from(found, truth));
}

void main() {
  test('the borders follow the drawn lines, over letters and shadows', () {
    final sheet = traceSheet(picture(), width, height);
    for (final (name, truth) in [('A', wideA), ('D', strip), ('B', wideB)]) {
      final best = sheet.fields
          .map((f) => missed(truth, f.ring))
          .fold(double.infinity, min);
      printOnFailure('$name ${sheet.fields.map((f) => f.ring)}');
      // the short ends of a narrow strip lose a pixel more at the corners
      expect(best, lessThan(name == 'D' ? 4.5 : 3.5), reason: name);
    }
    // nothing made of the patch or the writing
    expect(sheet.fields, hasLength(3));
  });

  test('straight sides stay straight', () {
    final sheet = traceSheet(picture(), width, height);
    final a = sheet.fields.reduce(
      (x, y) => missed(wideA, x.ring) < missed(wideA, y.ring) ? x : y,
    );
    expect(a.ring, hasLength(4));
  });

  test('the crops are placed on the parcel and keep its border', () {
    double ares(List<P> r) => areaOf([geoRing(r)]) / 100;
    final areas = {
      'A': ares(wideA).round(),
      'D': ares(strip).round(),
      'B': ares(wideB).round(),
    };
    final outline = [geoRing(parcel)];
    final read = readSheet(
      picture(),
      width,
      height,
      areas,
      areas.keys.toSet(),
      outline,
    );
    expect(read, isNotNull);
    final rings = read!.$1;
    expect(rings.keys.toSet(), areas.keys.toSet());
    for (final e in rings.entries) {
      final size = areaOf([e.value]) / 100;
      expect(size, closeTo(areas[e.key]!, max(1, areas[e.key]! * 0.12)));
    }
    // the outer sides lie on the border of the parcel
    var on = 0;
    for (final r in rings.values) {
      for (final p in r) {
        if (snapToBorders(p, [outline], 0.2) != null) on++;
      }
    }
    expect(on, greaterThanOrEqualTo(6));
    // and nothing runs out of it
    for (final r in rings.values) {
      expect(areaOf([r], outline), closeTo(areaOf([r]), areaOf([r]) * 0.02));
    }
  });

  // plain rectangles in metres for the arithmetic of areas
  GeoPoint at(double x, double y) => flat.toGeo(x, y);
  List<GeoPoint> box(double x0, double x1, [double y0 = 0, double y1 = 400]) =>
      [at(x0, y0), at(x1, y0), at(x1, y1), at(x0, y1)];

  test('every crop gets its declared size to the are', () {
    final outline = [box(0, 210)];
    for (final line in [106.0, 103.2, 107.4]) {
      final fitted = fitToDeclared(
        {'B': box(0, line), 'C': box(line, 210)},
        {'B': 424, 'C': 416},
        outline,
      );
      expect(areaOf([fitted['B']!]) / 100, closeTo(424, 0.3));
      expect(areaOf([fitted['C']!]) / 100, closeTo(416, 0.3));
      expect(areaOf([fitted['B']!], [fitted['C']!]), lessThan(5));
      expect(areaOf([fitted['C']!], outline), closeTo(41600, 30));
    }
  });

  test('a crop read far too small is left alone', () {
    final rings = {'B': box(0, 50)};
    final fitted = fitToDeclared(rings, {'B': 424}, [box(0, 210)]);
    expect(areaOf([fitted['B']!]), closeTo(20000, 30));
  });

  test('each crop comes from the map which shows it best', () {
    final outline = [box(0, 210)];
    final chosen = bestOfMaps(
      [
        ({'B': box(0, 90), 'C': box(106, 210)}, 0.4),
        ({'B': box(0, 106)}, 1.1),
        // a map which lies wrong is not asked at all
        ({'C': box(0, 104)}, 4.0),
      ],
      {'B': 424, 'C': 416},
      outline,
    );
    expect(areaOf([chosen['B']!]) / 100, closeTo(424, 0.5));
    expect(areaOf([chosen['C']!]) / 100, closeTo(416, 0.5));
    expect(chosen['C']!.first.lon, greaterThan(chosen['B']!.first.lon));
  });

  test('a narrow plot takes its sides from the neighbours', () {
    final outline = [box(0, 210)];
    // the middle one is read short and a little off the lines around it
    final areas = {'B': 400, 'D': 4, 'C': 436};
    final rings = fromNeighbours(
      {'B': box(0, 100), 'D': box(100.1, 100.95, 2, 397), 'C': box(101, 210)},
      areas,
      outline,
    );
    expect(areaOf([rings['D']!]) / 100, closeTo(4, 0.05));
    expect(areaOf([rings['D']!], [rings['B']!]), lessThan(1));
    expect(areaOf([rings['D']!], [rings['C']!]), lessThan(1));
    expect(rings['B'], box(0, 100));
  });
}
