import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/domain/fert_plan.dart';
import 'package:miedza/domain/field_work.dart';
import 'package:miedza/domain/models.dart';
import 'package:miedza/domain/soil.dart';
import 'package:miedza/domain/sowing.dart';
import 'package:miedza/domain/water_rules.dart';
import 'package:miedza/ui/plan_page.dart';
import 'package:miedza/ui/soil_pages.dart';
import 'package:miedza/ui/work_pages.dart';

void main() {
  test('seed rate, soil classes, lime and limits', () {
    expect(seedRate(350, 45, 95), closeTo(165.8, 0.05));
    expect(phosphorusClass(5), SoilClass.veryLow);
    expect(phosphorusClass(12), SoilClass.medium);
    expect(potassiumClass(26, SoilCategory.medium), SoilClass.veryHigh);
    expect(magnesiumClass(2.5, SoilCategory.light), SoilClass.low);
    expect(limeNeed(4.4, SoilCategory.veryLight), LimeNeed.needed);
    expect(limeDose(5.0, SoilCategory.medium), 4.5);
    expect(limeDose(7.2, SoilCategory.light), 0);
    expect(maxNitrogen('crops.winter_wheat', SoilCategory.light), 180);
    expect(maxNitrogen('crops.grass'), isNull);
  });

  test('rules near water and on slopes', () {
    const flat = Parcel(id: 'a', number: '1', area: 100);
    expect(waterRules(flat, FertiliserType.mineral, 200), isEmpty);
    const steep = Parcel(
      id: 'b',
      number: '2',
      area: 100,
      water: NearWater.near,
      slope: true,
    );
    final rules = waterRules(steep, FertiliserType.mineral, 120);
    expect(rules.map((r) => r.$1), ['water.near', 'water.slope_dose']);
    expect(rules.first.$2['m'], 10);
    expect(Parcel.fromJson('b', steep.toJson()).slope, isTrue);
  });

  testWidgets('sowing is calculated, soil and plan are shown', (tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 9, 12));
    farm.saveParcel(const Parcel(id: 'p', number: '7', area: 500));
    const crop = Crop(
      id: 'c',
      name: 'Pszenica ozima',
      season: 2027,
      parts: [CropPart('p', 500)],
    );
    farm.saveCrop(crop);
    await tester.pumpWidget(
      MaterialApp(
        home: WorkForm(farm: farm, cropId: 'c'),
      ),
    );
    await tester.tap(find.byType(DropdownButtonFormField<WorkKind>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Siew lub sadzenie').last);
    await tester.pumpAndSettle();
    for (final (label, value) in [
      ('Obsada (roślin/m²)', '350'),
      ('MTZ (g)', '45'),
      ('Zdolność kiełkowania (%)', '90'),
    ]) {
      await tester.enterText(find.widgetWithText(TextField, label), value);
      await tester.pump();
    }
    expect(find.text('Na 5,00 ha: 875 kg nasion'), findsOneWidget);
    await tester.tap(find.text('Zapisz'));
    await tester.pumpAndSettle();
    expect(farm.worksOf('c').single.rate, '175');

    farm.saveSoilTest(
      SoilTest(
        id: 's',
        parcelId: 'p',
        date: DateTime(2027, 1, 1),
        category: SoilCategory.light,
        ph: '5,2',
        p2o5: '12',
      ),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp(home: SoilPage(farm: farm)));
    expect(find.textContaining('wapnowanie wskazane'), findsOneWidget);
    farm.saveFertPlan('c', const FertPlan(n: '190'));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp(home: PlanPage(farm: farm)));
    await tester.pumpAndSettle();
    expect(find.textContaining('180 kg/ha'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
