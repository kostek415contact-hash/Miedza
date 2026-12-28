import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/domain/field_work.dart';
import 'package:miedza/domain/models.dart';
import 'package:miedza/ui/app.dart';

void main() {
  test('nitrogen from each type of fertiliser', () {
    expect(FertiliserType.mineral.nitrogen(200, 34), 68);
    expect(FertiliserType.mineralLiquid.nitrogen(100, 42), 42);
    expect(FertiliserType.naturalSolid.nitrogen(30, 5), 150);
    expect(positive('0'), isNull);
    expect(positive('3,5'), 3.5);
    expect(formatAmount(68.0), '68');
    expect(formatAmount(12.25), '12,3');
  });

  test('periods', () {
    expect(nitrogenPeriodWarning(DateTime(2027, 1, 10)), 'winter');
    expect(nitrogenPeriodWarning(DateTime(2027, 2, 10)), 'february');
    expect(nitrogenPeriodWarning(DateTime(2027, 10, 16)), 'autumn');
    expect(nitrogenPeriodWarning(DateTime(2027, 10, 15)), isNull);
    expect(nitrogenPeriodWarning(DateTime(2027, 3, 1)), isNull);
  });

  testWidgets('plan work, fertilise, see both in order', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 4, 12));
    farm.saveParcel(const Parcel(id: 'p', number: '87', area: 1200));
    farm.saveCrop(
      const Crop(
        id: 'c',
        name: 'rzepak',
        season: 2027,
        parts: [CropPart('p', 600)],
      ),
    );
    farm.saveWork(
      Work(
        id: 'w',
        cropId: 'c',
        kind: WorkKind.harvest,
        date: DateTime(2027, 7, 20),
        done: false,
      ),
    );
    await tester.pumpWidget(MiedzaApp(farm: farm));

    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text).last);
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    Future<void> type(String label, String value) =>
        tester.enterText(find.widgetWithText(TextFormField, label), value);

    await tap('rzepak');
    await tap('Kolejność prac');
    await tap('Dodaj nawożenie');
    await type('Nawóz', 'saletra');
    await type('Dawka kg/ha', '200');
    await type('Zawartość azotu (% N)', '34');
    await tester.pumpAndSettle();
    expect(find.text('68 kg N/ha · razem 408 kg N'), findsOneWidget);
    await tap('Zapisz');
    expect(farm.fertilisations.single.nitrogenTotal, 408);
    expect(find.text('Nawożenie'), findsOneWidget);
    expect(find.textContaining('plan: 20.07.2027'), findsOneWidget);
    // a crop with a record cannot be removed
    expect(farm.canDeleteCrop(farm.crops.single), isFalse);
    expect(tester.takeException(), isNull);
  });
}
