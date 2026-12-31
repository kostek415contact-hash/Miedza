import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/fields/cut.dart';
import 'package:miedza/domain/fields/geo.dart';
import 'package:miedza/domain/fields/shapes.dart';

void main() {
  final flat = Flat((lat: 52.8, lon: 17.2));
  GeoPoint at(double x, double y) => flat.toGeo(x, y);
  // a neighbour with a gently bent left border
  final Rings neighbour = [
    [at(100, 0), at(200, 0), at(200, 100), at(100, 100), at(105, 50)],
  ];
  Matcher near(double x, double y) => predicate<GeoPoint>((p) {
    final (a, b) = flat.toMetres(p);
    return (a - x).abs() < 0.3 && (b - y).abs() < 0.3;
  }, 'near $x, $y');

  test('a point is pulled to a corner, then to a side', () {
    expect(snapToBorders(at(97, 3), [neighbour], 8), near(100, 0));
    expect(snapToBorders(at(150, 104), [neighbour], 8), near(150, 100));
    expect(snapToBorders(at(50, 50), [neighbour], 8), isNull);
  });

  test('a side follows a bent border, but not round a corner', () {
    final way = borderBetween(at(100, 0), at(100, 100), [neighbour]);
    expect(way, [near(105, 50)]);
    expect(borderBetween(at(100, 100), at(100, 0), [neighbour]), [
      near(105, 50),
    ]);
    // the two ends of the diagonal stay joined by a straight line
    expect(borderBetween(at(100, 0), at(200, 100), [neighbour]), isEmpty);
  });
}
