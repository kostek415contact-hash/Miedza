import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/field_plan.dart';
import 'package:miedza/domain/geo.dart';
import 'package:miedza/domain/shapes.dart';

/// A strip about 68 m wide and 670 m long, south to north.
final _strip = parseOutline(
  'POLYGON((17 52,17.001 52,17.001 52.006,17 52.006,17 52))',
);
final _south = parseOutline(
  'POLYGON((17 52,17.001 52,17.001 52.003,17 52.003,17 52))',
);
final _north = parseOutline(
  'POLYGON((17 52.003,17.001 52.003,17.001 52.006,17 52.006,17 52.003))',
);

void main() {
  PlanField field({(GeoPoint, GeoPoint)? access, bool soils = true}) =>
      PlanField(
        id: 'p',
        area: 400,
        ground: _strip,
        classes: soils ? [('RV', _south), ('RIIIb', _north)] : const [],
        access: access,
      );

  /// How far north and south a piece reaches.
  double length(PlanPiece p) {
    final lats = [for (final r in p.shape) ...r.map((x) => x.lat)];
    return lats.reduce(max) - lats.reduce(min);
  }

  List<PlanPiece> halves(PlanField f) => planFields(
    season: 2027,
    fields: [f],
    wanted: {'crops.maize': 200, 'crops.winter_barley': 200},
  ).pieces;

  test('wheat goes to the better end and rye to the light one', () {
    final plan = planFields(
      season: 2027,
      fields: [field()],
      wanted: {'crops.winter_rye': 200, 'crops.winter_wheat': 200},
    );
    expect(plan.missing, isEmpty);
    expect(plan.idle, isEmpty);
    final wheat = plan.pieces.singleWhere(
      (p) => p.crop == 'crops.winter_wheat',
    );
    final rye = plan.pieces.singleWhere((p) => p.crop == 'crops.winter_rye');
    expect(wheat.soil, greaterThan(4.5));
    expect(rye.soil, lessThan(2.5));
    expect(wheat.shape.first.first.lat, greaterThan(52.0029));
    // halves of the drawn ground
    expect(areaOf(wheat.shape), closeTo(areaOf(_strip) / 2, 100));
  });

  test('on even ground the belts run along the parcel', () {
    for (final p in halves(field(soils: false))) {
      expect(length(p), closeTo(0.006, 0.0001));
    }
  });

  test('every belt reaches the way in', () {
    // over the short northern edge: belts along the parcel, whatever the soil
    for (final p in halves(
      field(access: ((lat: 52.006, lon: 17), (lat: 52.006, lon: 17.001))),
    )) {
      expect(length(p), closeTo(0.006, 0.0001));
    }
    // along the long western side: belts across
    for (final p in halves(
      field(access: ((lat: 52, lon: 17), (lat: 52.006, lon: 17))),
    )) {
      expect(length(p), closeTo(0.003, 0.0001));
    }
  });

  test('no scraps: a small rest goes with its neighbour', () {
    final plan = planFields(
      season: 2027,
      fields: [field()],
      wanted: {'crops.winter_rye': 399},
    );
    expect(plan.pieces.single.area, 400);
    expect(plan.idle, isEmpty);
  });

  test('says what found no place and what stays empty', () {
    final much = planFields(
      season: 2027,
      fields: [field()],
      wanted: {'crops.maize': 500},
    );
    expect(much.missing['crops.maize'], 100);
    final little = planFields(
      season: 2027,
      fields: [field()],
      wanted: {'crops.maize': 100},
    );
    expect(little.idle['p'], 300);
    expect(little.pieces.single.area, 100);
  });
}
