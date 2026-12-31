import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/domain/models.dart';
import 'package:miedza/domain/rotation.dart';
import 'package:miedza/domain/rotation_extras.dart';
import 'package:miedza/domain/soil.dart';
import 'package:miedza/ui/rotation_page.dart';

Crop _crop(int season, String name, String parcel, int area) => Crop(
  id: '$season$name$parcel',
  name: name,
  season: season,
  parts: [CropPart(parcel, area)],
);

void main() {
  test('GAEC 7: rotation or diversification', () {
    String key(String n) => n;
    final one = gaec7(2027, [_crop(2027, 'crops.maize', 'a', 2000)], key);
    expect((one.applies, one.met), (true, false));
    final rotated = gaec7(2027, [
      _crop(2026, 'crops.winter_wheat', 'a', 2000),
      _crop(2027, 'crops.maize', 'a', 2000),
    ], key);
    expect((rotated.rotation, rotated.diversification), (true, false));
    final mixed = gaec7(2027, [
      _crop(2027, 'crops.maize', 'a', 1500),
      _crop(2027, 'crops.winter_rye', 'b', 1000),
    ], key);
    expect((mixed.rotation, mixed.diversification), (false, true));
    final long = gaec7(2027, [
      for (var y = 2024; y <= 2027; y++) _crop(y, 'crops.maize', 'a', 2000),
    ], key);
    expect(long.fourth, ['a']);
    expect(gaec7(2027, [_crop(2027, 'crops.maize', 'a', 900)], key).met, true);
  });

  test('proposals keep breaks and mind the soil', () {
    final list = proposals(
      season: 2027,
      history: {2026: 'crops.winter_wheat', 2025: 'crops.winter_rape'},
      wanted: ['crops.winter_wheat', 'crops.winter_rape', 'crops.peas'],
    );
    expect(list.first.key, 'crops.peas');
    expect(list.last.key, 'crops.winter_wheat');
    final light = proposals(
      season: 2027,
      history: const {},
      wanted: ['crops.sugar_beet', 'crops.winter_rye'],
      soil: SoilCategory.light,
    );
    expect(light.first.key, 'crops.winter_rye');
  });

  test('the plan spreads crops and follows an own order', () {
    PlanParcel parcel(String id, [Map<int, String> history = const {}]) =>
        (id: id, area: 1000, history: history, soil: null);
    final spread = planRotation(
      season: 2027,
      years: 2,
      parcels: [parcel('a'), parcel('b')],
      wanted: ['crops.maize', 'crops.peas'],
    );
    expect(spread[2027]!.values.toSet(), {'crops.maize', 'crops.peas'});
    expect(spread[2028]!['a'], isNot(spread[2027]!['a']));
    final own = planRotation(
      season: 2027,
      years: 2,
      parcels: [
        parcel('a', {2026: 'crops.peas'}),
        parcel('b', {2027: 'crops.maize'}),
      ],
      wanted: const [],
      sequence: ['crops.peas', 'crops.maize'],
    );
    expect(own[2027], {'a': 'crops.maize'});
    expect(own[2028], {'a': 'crops.peas', 'b': 'crops.peas'});
  });

  test('the plan follows the habits of the farm', () {
    PlanParcel parcel(String id, String crop) => (
      id: id,
      area: 1000,
      history: {2026: crop, 2025: 'crops.grass', 2024: 'crops.grass'},
      soil: null,
    );
    expect(
      habitualShares(2027, [
        (area: 1000, history: {2026: 'crops.maize', 2025: 'crops.peas'}),
      ]),
      {'crops.maize': 0.5, 'crops.peas': 0.5},
    );
    expect(sownTooLate('crops.winter_rape', 'crops.maize'), true);
    final plan = planRotation(
      season: 2027,
      years: 1,
      parcels: [parcel('a', 'crops.maize'), parcel('b', 'crops.grass')],
      wanted: ['crops.winter_rape', 'crops.winter_wheat'],
    );
    // grass of many years stays, rape cannot follow maize
    expect(plan[2027], {'a': 'crops.winter_wheat'});
  });

  test('limits, banned crops, fixed fields and crops set by hand', () {
    PlanParcel parcel(String id, int area) =>
        (id: id, area: area, history: const {}, soil: null);
    final plan = planRotation(
      season: 2027,
      years: 1,
      parcels: [
        parcel('a', 1000),
        parcel('b', 800),
        parcel('c', 600),
        parcel('d', 400),
      ],
      wanted: ['crops.peas', 'crops.spring_oats'],
      limits: {
        'crops.maize': (min: 800, max: 900),
        'crops.peas': (min: null, max: 300),
      },
      fixed: {'c'},
      banned: {
        'a': {'crops.maize'},
      },
      pins: {
        2027: {'d': 'crops.potato'},
      },
    );
    expect(plan[2027], {
      'd': 'crops.potato',
      'a': 'crops.spring_oats',
      'b': 'crops.maize',
    });
  });

  test('a block of fields, acid soil and diseases', () {
    PlanParcel parcel(String id, int area) =>
        (id: id, area: area, history: const {}, soil: null);
    final plan = planGrouped(
      groups: {'a': 'x', 'c': 'x'},
      parcels: [parcel('a', 900), parcel('b', 600), parcel('c', 300)],
      plan: (merged, _) {
        expect(merged.map((p) => (p.id, p.area)), [('a', 1200), ('b', 600)]);
        return planRotation(
          season: 2027,
          years: 1,
          parcels: merged,
          wanted: ['crops.sugar_beet', 'crops.spring_oats'],
          acid: {'a', 'b'},
        );
      },
    );
    expect(plan[2027]!['a'], 'crops.spring_oats');
    expect(plan[2027]!['c'], plan[2027]!['a']);
    expect(breaksFor(defaultBreaks, [Disease.clubroot])[CropGroup.rape], 6);
  });

  test('manure, harvest crowding, catch crops and nutrients', () {
    expect(manureOrder([('crops.maize', 500), ('crops.potato', 200)], 100), {
      1: 60.0,
      0: 40.0,
    });
    expect(
      crowded([
        ('crops.maize', 500),
        ('crops.maize', 500),
        ('crops.peas', 100),
      ]),
      Harvest.autumn,
    );
    expect(catchCropFits('crops.winter_wheat', 'crops.maize'), true);
    expect(catchCropFits('crops.winter_wheat', 'crops.winter_rape'), false);
    expect(needs('crops.winter_wheat', 100, 10).$1, 200.0);
  });

  testWidgets('the automatic plan is added to the crops', (tester) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 2, 1));
    farm.saveParcel(const Parcel(id: 'a', number: '12', area: 500));
    farm.setRotationCrops({'crops.peas', 'crops.maize'});
    farm.setRotationLimit('crops.maize', 200, null);
    farm.setRotationPin(2028, 'a', 'crops.potato');
    expect(farm.rotationLimits['crops.maize'], (min: 200, max: null));
    expect(farm.rotationPins[2028], {'a': 'crops.potato'});
    farm.setRotationSplit(2029, 'a', {'crops.potato': 4, 'crops.maize': 90});
    expect(farm.rotationPins[2029], {'a': 'crops.maize'});
    expect(farm.rotationSplits[2029]!['a'], {
      'crops.potato': 4,
      'crops.maize': 90,
    });
    farm.setRotationSplit(2029, 'a', {});
    expect(farm.rotationSplits[2029], isNull);
    await tester.pumpWidget(MaterialApp(home: RotationPlanPage(farm: farm)));
    final save = find.widgetWithText(FilledButton, 'Przyjmij ten plan');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Dodaj'));
    await tester.pumpAndSettle();
    expect(farm.crops.map((c) => c.season).toSet(), {2027, 2028, 2029});
    expect(tester.takeException(), isNull);
  });

  testWidgets('a proposal becomes a crop', (tester) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 2, 1));
    farm.saveParcel(const Parcel(id: 'a', number: '12', area: 500));
    farm.saveCrop(_crop(2026, 'Pszenica ozima', 'a', 500));
    farm.setRotationCrops({'crops.peas'});
    await tester.pumpWidget(MaterialApp(home: RotationPage(farm: farm)));
    final chosen = find.widgetWithText(FilledButton, 'Zapisz wybrane');
    await tester.ensureVisible(chosen);
    await tester.pumpAndSettle();
    await tester.tap(chosen);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Dodaj'));
    await tester.pumpAndSettle();
    expect(farm.crops.where((c) => c.season == 2027).single.name, 'Groch');
    expect(tester.takeException(), isNull);
  });
}
