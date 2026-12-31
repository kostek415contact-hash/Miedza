import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/fields/shapes.dart';

void main() {
  // a made-up field, 200 m by 50 m
  const lon = 0.00146, lat = 0.00045;
  final Rings field = [
    [
      (lat: 52.0, lon: 17.0),
      (lat: 52.0, lon: 17.0 + lon * 2),
      (lat: 52.0 + lat, lon: 17.0 + lon * 2),
      (lat: 52.0 + lat, lon: 17.0),
    ],
  ];

  test('a long field is as wide as its short side', () {
    expect(typicalWidth(field), closeTo(40, 3));
    expect(typicalWidth(const []), isNull);
  });
}
