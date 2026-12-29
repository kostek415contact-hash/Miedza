import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/domain/models.dart';
import 'package:miedza/domain/rotation.dart';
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

  testWidgets('the automatic plan is added to the crops', (tester) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 2, 1));
    farm.saveParcel(const Parcel(id: 'a', number: '12', area: 500));
    farm.setRotationCrops({'crops.peas', 'crops.maize'});
    await tester.pumpWidget(MaterialApp(home: RotationPlanPage(farm: farm)));
    await tester.tap(find.widgetWithText(FilledButton, 'Dodaj plan do upraw'));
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
    await tester.tap(find.widgetWithText(TextButton, 'Dodaj'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Dodaj').last);
    await tester.pumpAndSettle();
    expect(farm.crops.where((c) => c.season == 2027).single.name, 'Groch');
    expect(tester.takeException(), isNull);
  });
}
