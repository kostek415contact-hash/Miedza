import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/fields/cut.dart';
import 'package:miedza/domain/fields/geo.dart';
import 'package:miedza/domain/fields/scale_to.dart';

void main() {
  final flat = Flat((lat: 52.9, lon: 17.2));
  List<GeoPoint> box(double w, double s, double e, double n) => [
    flat.toGeo(w, s),
    flat.toGeo(e, s),
    flat.toGeo(e, n),
    flat.toGeo(w, n),
  ];
  // a parcel 100 m wide and 200 m long
  final parcel = box(0, 0, 100, 200);
  final parcels = [
    [
      [...parcel, parcel.first],
    ],
  ];
  double area(List<GeoPoint> r) => overlap(r, [
    [...parcel, parcel.first],
  ]);

  test('the free side moves until the area fits', () {
    for (final west in [30.0, 85.0]) {
      final got = scaleTo(box(west, 0, 100, 200), parcels, 4000, area)!;
      expect(area(got), closeTo(4000, 5));
      expect(
        got.map((p) => flat.toMetres(p).$1).reduce((a, b) => a < b ? a : b),
        closeTo(80, 0.2),
      );
    }
  });

  test('a whole parcel is cut to a strip along its longest side', () {
    final got = scaleTo(parcel, parcels, 5000, area)!;
    expect(area(got), closeTo(5000, 5));
    final xs = got.map((p) => flat.toMetres(p).$1.round()).toSet();
    expect(
      xs.reduce((a, b) => a > b ? a : b) - xs.reduce((a, b) => a < b ? a : b),
      25,
    );
  });

  test('more than there is', () {
    expect(scaleTo(box(50, 0, 100, 200), parcels, 90000, area), isNull);
  });
}
