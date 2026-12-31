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

  List<PlanPiece> halves(PlanField f, {bool along = true}) => planFields(
    season: 2027,
    fields: [f],
    along: along,
    wanted: {'crops.maize': 200, 'crops.winter_barley': 200},
  ).pieces;

  test('wheat goes to the better end and rye to the light one', () {
    final plan = planFields(
      season: 2027,
      fields: [field()],
      along: false,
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

  test('along by default, across when asked, both square to the sides', () {
    for (final p in halves(field(soils: false), along: false)) {
      expect(length(p), closeTo(0.003, 0.0001));
    }
    for (final p in halves(field(soils: false))) {
      expect(length(p), closeTo(0.006, 0.0001));
    }
    // a slanted way in does not tilt the cuts
    for (final p in halves(
      field(access: ((lat: 52.006, lon: 17), (lat: 52.0058, lon: 17.001))),
      along: false,
    )) {
      expect(length(p), closeTo(0.003, 0.0001));
    }
  });

  test('from a way in at an end the early harvest comes first', () {
    final pieces = halves(
      field(access: ((lat: 52.006, lon: 17), (lat: 52.006, lon: 17.001))),
      along: false,
    );
    double south(PlanPiece p) =>
        [for (final r in p.shape) ...r.map((x) => x.lat)].reduce(min);
    final barley = pieces.singleWhere((p) => p.crop == 'crops.winter_barley');
    final maize = pieces.singleWhere((p) => p.crop == 'crops.maize');
    expect(south(barley), greaterThan(south(maize)));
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

  test('four ares of potatoes stay four ares, in a short block', () {
    final plan = planFields(
      season: 2027,
      fields: [field(soils: false)],
      wanted: {'crops.winter_wheat': 396, 'crops.potato': 4},
    );
    expect(plan.missing, isEmpty);
    final potato = plan.pieces.singleWhere((p) => p.crop == 'crops.potato');
    expect(potato.area, 4);
    // 4 of 400 ares of the drawing, about 20 m by 20 m
    expect(areaOf(potato.shape), closeTo(areaOf(_strip) / 100, 15));
    // a short strip: about 7 m by 57 m
    expect(length(potato), closeTo(0.00055, 0.0001));
    final alone = planFields(
      season: 2027,
      fields: [field(soils: false)],
      wanted: {'crops.potato': 4},
    );
    expect(alone.pieces.single.area, 4);
    expect(alone.idle['p'], 396);
  });

  test('by a gate in a corner the early harvest comes first', () {
    // a gate at the western end of the short northern edge
    final pieces = halves(
      along: true,
      field(
        soils: false,
        access: ((lat: 52.006, lon: 17), (lat: 52.006, lon: 17.0002)),
      ),
    );
    double west(PlanPiece p) =>
        [for (final r in p.shape) ...r.map((x) => x.lon)].reduce(min);
    final barley = pieces.singleWhere((p) => p.crop == 'crops.winter_barley');
    final maize = pieces.singleWhere((p) => p.crop == 'crops.maize');
    expect(west(barley), lessThan(west(maize)));
  });

  test('whole parcels go to one crop before any parcel is shared', () {
    PlanField f(String id, int area, String outline) =>
        PlanField(id: id, area: area, ground: parseOutline(outline));
    const box = 'POLYGON((17 52,17.001 52,17.001 52.006,17 52.006,17 52))';
    final plan = planFields(
      season: 2027,
      fields: [f('big', 840, box), f('a', 351, box), f('b', 328, box)],
      wanted: {
        'crops.winter_wheat': 433,
        'crops.spring_barley': 405,
        'crops.maize': 350,
        'crops.winter_triticale': 328,
      },
    );
    Map<String, Set<String>> on = {};
    for (final p in plan.pieces) {
      (on[p.field] ??= {}).add(p.crop);
    }
    expect(on['a'], {'crops.maize'});
    expect(on['b'], {'crops.winter_triticale'});
    expect(on['big'], {'crops.winter_wheat', 'crops.spring_barley'});
    expect(plan.pieces.length, 4);
    expect(plan.missing, isEmpty);
  });

  test('a pin holds, habit keeps the small plot where it was', () {
    const box = 'POLYGON((17 52,17.001 52,17.001 52.006,17 52.006,17 52))';
    PlanField f(String id, {Set<String> grown = const {}}) =>
        PlanField(id: id, area: 400, ground: parseOutline(box), grown: grown);
    final pinned = planFields(
      season: 2027,
      fields: [f('a'), f('b')],
      wanted: {'crops.maize': 400, 'crops.winter_rye': 400},
      pinned: {'crops.maize': 'b'},
    );
    expect(
      pinned.pieces.singleWhere((p) => p.crop == 'crops.maize').field,
      'b',
    );
    final habit = planFields(
      season: 2027,
      fields: [
        f('a'),
        f('b', grown: {'crops.potato'}),
      ],
      wanted: {'crops.potato': 4, 'crops.winter_rye': 796},
    );
    expect(
      habit.pieces.singleWhere((p) => p.crop == 'crops.potato').field,
      'b',
    );
  });

  test('the rotation keeps crops off parcels', () {
    const box = 'POLYGON((17 52,17.001 52,17.001 52.006,17 52.006,17 52))';
    final plan = planFields(
      season: 2027,
      fields: [
        PlanField(
          id: 'a',
          area: 400,
          ground: parseOutline(box),
          banned: const {'crops.maize'},
        ),
        PlanField(id: 'b', area: 400, ground: parseOutline(box), fixed: true),
      ],
      wanted: {'crops.maize': 200, 'crops.winter_rye': 200},
    );
    expect(plan.pieces.map((p) => (p.field, p.crop)), [
      ('a', 'crops.winter_rye'),
    ]);
    expect(plan.missing['crops.maize'], 200);
  });
}
