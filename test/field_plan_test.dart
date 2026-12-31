import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/fields/field_plan.dart';
import 'package:miedza/domain/fields/geo.dart';

void main() {
  // about 69 m by 667 m
  final field = PlanField(
    id: 'a',
    area: 400,
    ground: parseOutline(
      'POLYGON((17 52,17.001 52,17.001 52.006,17 52.006,17 52))',
    ),
  );
  double width(PlanPiece p) {
    final lons = [for (final r in p.shape) ...r.map((x) => x.lon)];
    lons.sort();
    return lons.last - lons.first;
  }

  test('belts run along the parcel in the order given', () {
    final laid = ParcelLayout(field).lay([('x', 300), ('y', 100)]);
    expect(laid.pieces.map((p) => (p.crop, p.area)), [('x', 300), ('y', 100)]);
    expect(width(laid.pieces[0]), closeTo(0.00075, 0.00002));
    expect(width(laid.pieces[1]), closeTo(0.00025, 0.00002));
    expect(laid.borders.map((b) => (b.left, b.right)), [(0, 1)]);
  });

  test('dragging a border gives to one side what it takes from the other', () {
    final laid = ParcelLayout(field).lay([('x', 300), ('y', 100)]);
    final border = laid.borders.single;
    final moved = laid.drag(border, (lat: 52.003, lon: 17.0005));
    expect(moved[0]! + moved[1]!, 400);
    expect(moved[0], closeTo(200, 3));
    // neither side becomes a thread
    final far = laid.drag(border, (lat: 52.003, lon: 17.01));
    expect(far[1], greaterThanOrEqualTo(60));
  });

  test('with a drill width the belt is a whole number of passes wide', () {
    final laid = ParcelLayout(field).lay([('x', 300), ('y', 100)]);
    expect(laid.beltWidth(0), closeTo(51.6, 1.5));
    final moved = laid.drag(laid.borders.single, (
      lat: 52.003,
      lon: 17.0005,
    ), step: 4);
    final again = ParcelLayout(field).lay([('x', moved[0]!), ('y', moved[1]!)]);
    final passes = again.beltWidth(0)! / 4;
    expect((passes - passes.round()).abs(), lessThan(0.1));
  });

  test('free ground is left after the last crop', () {
    final laid = ParcelLayout(field).lay([('x', 200)]);
    expect(laid.borders.single.right, isNull);
    final moved = laid.drag(laid.borders.single, (lat: 52.003, lon: 17.01));
    expect(moved, {0: 400});
  });

  test('four ares of potatoes are a short plot, not a thread', () {
    final laid = ParcelLayout(field).lay([('x', 396), ('potato', 4)]);
    final potato = laid.pieces.last;
    final lats = [for (final r in potato.shape) ...r.map((p) => p.lat)];
    lats.sort();
    expect(lats.last - lats.first, lessThan(0.0007));
    expect(potato.area, 4);
  });
}
