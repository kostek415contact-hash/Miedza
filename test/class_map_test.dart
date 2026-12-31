import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/fields/class_map.dart';
import 'package:miedza/domain/fields/geo.dart';

void main() {
  const size = 200;
  const box = (west: 17.0, south: 52.0, east: 17.002, north: 52.002);
  final parcel = parseOutline(
    'POLYGON((17.0002 52.0002,17.0018 52.0002,17.0018 52.0018,'
    '17.0002 52.0018,17.0002 52.0002))',
  );

  test('a dashed line cuts the parcel in two which fill it', () {
    final ink = Uint8List(size * size);
    for (var y = 0; y < size; y++) {
      // ten drawn, six left out, as the register draws
      if (y % 16 < 10) ink[y * size + 80] = 255;
    }
    final pieces = splitByLines(ink, size, size, box, parcel);
    expect(pieces, hasLength(2));
    // the parcel is 160 pixels square, the line 60 from its western side
    final sizes = [for (final p in pieces) p.pixels]..sort();
    expect(sizes.first + sizes.last, 160 * 160);
    expect(sizes.first, closeTo(60 * 160, 200));
    for (final piece in pieces) {
      expect(insideOutline(piece.middle, piece.rings), isTrue);
      expect(insideOutline(piece.middle, parcel), isTrue);
    }
  });

  test('a name in the middle does not make a piece', () {
    final ink = Uint8List(size * size);
    for (var y = 90; y < 98; y++) {
      for (var x = 90; x < 112; x++) {
        if ((x + y) % 3 == 0) ink[y * size + x] = 255;
      }
    }
    final pieces = splitByLines(ink, size, size, box, parcel);
    expect(pieces.single.pixels, 160 * 160);
  });

  test('a parcel off the picture has no pieces', () {
    final away = parseOutline('POLYGON((18 53,18.001 53,18.001 53.001,18 53))');
    expect(
      splitByLines(Uint8List(size * size), size, size, box, away),
      isEmpty,
    );
  });

  test('the areas add up to the parcel and are kept as text', () {
    const a = (lat: 52.0, lon: 17.0);
    const ring = [a, (lat: 52.0, lon: 17.001), (lat: 52.001, lon: 17.001)];
    final shapes = shapesOf(const [
      ClassPiece([ring], 1, a, 'RV'),
      ClassPiece([ring], 1, a, 'RIVa'),
      ClassPiece([ring], 1, a),
    ], 100);
    expect(shapes.fold(0, (sum, s) => sum + s.area), 100);
    final back = readClassMap(classMapText(shapes));
    expect([for (final s in back) s.name], ['RV', 'RIVa', '']);
    expect(back.first.rings.single.length, greaterThanOrEqualTo(3));
    expect(readClassMap('nonsense'), isEmpty);
    expect(classChoices('Br/RIVa,RV').take(2), ['RIVa', 'RV']);
  });
}
