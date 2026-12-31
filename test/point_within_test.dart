import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/fields/geo.dart';

void main() {
  test('the name of a slanted parcel stays inside it', () {
    const rings = [
      [
        (lat: 52.0, lon: 19.0),
        (lat: 52.0, lon: 19.001),
        (lat: 52.01, lon: 19.009),
        (lat: 52.01, lon: 19.008),
      ],
    ];
    for (final down in [0.04, 0.5]) {
      expect(insideOutline(pointWithin(rings, down: down), rings), isTrue);
    }
    expect(pointWithin(rings, down: 0.04).lat, greaterThan(52.009));
  });
}
