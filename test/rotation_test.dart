import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/rotation/rotation.dart';
import 'package:miedza/domain/rotation/rotation_extras.dart';
import 'package:miedza/domain/fields/soil.dart';
import 'package:miedza/ui/rotation/rotation_page.dart';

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

  test('nutrients, harvest crowding and longer breaks', () {
    expect(sownTooLate('crops.winter_rape', 'crops.maize'), true);
    expect(breaksFor(defaultBreaks, [Disease.clubroot])[CropGroup.rape], 6);
    expect(
      crowded([
        ('crops.maize', 500),
        ('crops.maize', 500),
        ('crops.peas', 100),
      ]),
      Harvest.autumn,
    );
    expect(needs('crops.winter_wheat', 100, 10).$1, 200.0);
  });

  testWidgets('crops are set by hand on a parcel', (tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 2, 1));
    farm.saveParcel(const Parcel(id: 'a', number: '12', area: 500));
    farm.saveCrop(_crop(2026, 'Pszenica ozima', 'a', 500));
    farm.setRotationCrops({'crops.peas'});
    farm.setBanned('a', {'crops.maize'});
    expect(farm.bannedOn('a'), {'crops.maize'});
    await tester.pumpWidget(
      MaterialApp(
        home: ParcelPlanPage(farm: farm, parcel: 'a', season: 2027),
      ),
    );
    // nothing is chosen until the farmer does it
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.widgetWithText(ActionChip, 'Groch'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(FilledButton, 'Zapisz jako uprawy sezonu 2027'),
    );
    await tester.pumpAndSettle();
    final made = farm.crops.singleWhere((c) => c.season == 2027);
    expect((made.name, made.area), ('Groch', 500));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a changed size is written to the crop there was', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 2, 1));
    farm.saveParcel(
      const Parcel(
        id: 'a',
        number: '12',
        area: 500,
        outline: 'POLYGON((17 52,17.001 52,17.001 52.007,17 52.007,17 52))',
      ),
    );
    farm.saveCrop(_crop(2027, 'Groch', 'a', 500));
    await tester.pumpWidget(
      MaterialApp(
        home: ParcelPlanPage(farm: farm, parcel: 'a', season: 2027),
      ),
    );
    await tester.enterText(find.byType(TextField), '3,00');
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(FilledButton, 'Zapisz jako uprawy sezonu 2027'),
    );
    await tester.pumpAndSettle();
    final crop = farm.crops.single;
    expect(
      (crop.id, crop.area),
      (
        '2027Groch'
            'a',
        300,
      ),
    );
    expect(crop.shape, isNotEmpty);
  });

  testWidgets('the table and the sums of the season are shown', (tester) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 2, 1));
    farm.saveParcel(const Parcel(id: 'a', number: '12', area: 500));
    farm.saveCrop(_crop(2027, 'Groch', 'a', 200));
    farm.saveCrop(_crop(2027, 'Kukurydza', 'a', 300));
    await tester.pumpWidget(MaterialApp(home: RotationPage(farm: farm)));
    expect(find.textContaining(' + '), findsOneWidget);
    expect(find.text('Groch: 2,00 ha'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
