import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/fields/free_ground.dart';
import 'package:miedza/domain/fields/geo.dart';

/// A rectangle of about [east] by [north] metres, starting [x] metres east of
/// a made-up corner.
List<List<GeoPoint>> box(double x, double east, double north) {
  GeoPoint at(double dx, double dy) =>
      (lat: 52 + dy / 111320, lon: 19 + dx / 68540);
  return [
    [at(x, 0), at(x + east, 0), at(x + east, north), at(x, north)],
  ];
}

void main() {
  test('finds the piece with nothing sown on it', () {
    final found = freeGround(box(0, 100, 100), [box(0, 80, 100)]);
    expect(found, hasLength(1));
    expect(found.single.area, closeTo(20, 1));
    expect(insideOutline(found.single.middle, box(80, 20, 100)), isTrue);
  });

  test('a narrow strip between maps is not free ground', () {
    expect(freeGround(box(0, 100, 100), [box(0, 98, 100)]), isEmpty);
    expect(freeGround(box(0, 100, 100), [box(0, 100, 100)]), isEmpty);
  });

  test('figures on the map add up to the figure of the parcel', () {
    const middle = (lat: 52.0, lon: 19.0);
    final shared = shareFree(const [
      FreePatch(11, middle),
      FreePatch(11, middle),
      FreePatch(11, middle),
    ], 32);
    expect(shared.fold(0, (s, p) => s + p.area), 32);
    expect(shareFree(shared, 0), isEmpty);
  });
}
