import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/records/field_work.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/ui/home/app.dart';
import 'package:miedza/ui/records/fertilisation_form.dart';

void main() {
  test('nitrogen from each type of fertiliser', () {
    expect(FertiliserType.mineral.perHa(200, 34), 68);
    expect(FertiliserType.mineralLiquid.perHa(100, 42), 42);
    expect(FertiliserType.naturalSolid.perHa(30, 5), 150);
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

  testWidgets('a fertiliser without nitrogen from the catalogue', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 1, 12));
    farm.saveParcel(const Parcel(id: 'p', number: '1', area: 500));
    farm.saveCrop(
      const Crop(
        id: 'c',
        name: 'żyto',
        season: 2027,
        parts: [CropPart('p', 500)],
      ),
    );
    await tester.pumpWidget(MiedzaApp(farm: farm));

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder.last);
      await tester.tap(finder.last);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Pola'));
    await tap(find.textContaining('żyto · '));
    await tap(find.text('+ Zapisz pracę'));
    await tap(find.text('Dodaj nawożenie'));
    await tap(find.textContaining('Baza nawozów'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Szukaj nawozu'),
      'potas',
    );
    await tester.pumpAndSettle();
    await tap(find.text('Sól potasowa 60%'));
    await tap(find.widgetWithText(ChoiceChip, '200'));
    expect(find.text('K2O: 120 kg/ha'), findsOneWidget);
    expect(find.text('Nawozu na to pole: 1000 kg'), findsOneWidget);
    // no warning about the nitrogen periods in January
    await tap(find.text('Zapisz nawożenie'));
    final saved = farm.fertilisations.single;
    expect(saved.nitrogenPerHa, 0);
    expect(saved.nutrientPerHa(Nutrient.k2o), 120);
    final again = Fertilisation.fromJson(saved.id, saved.toJson());
    expect(again.nutrients, {Nutrient.k2o: '60'});
    expect(
      fertilisationsCsv([saved], ['x'], (t) => '').split('\r\n').length,
      2,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the database follows the type of fertiliser', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 4, 12));
    await tester.pumpWidget(
      MaterialApp(
        home: FertilisationForm(farm: farm, cropId: 'c'),
      ),
    );
    expect(find.text('Najpierw dodaj uprawę w zakładce Pola.'), findsOneWidget);
    farm.saveCrop(
      const Crop(
        id: 'c',
        name: 'żyto',
        season: 2027,
        parts: [CropPart('p', 500)],
      ),
    );
    farm.saveParcel(const Parcel(id: 'p', number: '1', area: 500));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: FertilisationForm(farm: farm, cropId: 'c'),
      ),
    );

    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text).last);
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    Future<void> tapBase() async {
      await tester.ensureVisible(find.textContaining('Baza nawozów'));
      await tester.tap(find.textContaining('Baza nawozów'));
      await tester.pumpAndSettle();
    }

    await tapBase();
    expect(find.text('Azotowe'), findsOneWidget);
    expect(find.text('RSM 32'), findsNothing);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    await tap('Mineralny stały');
    await tap('Mineralny płynny (np. RSM)');
    await tapBase();
    expect(find.text('RSM 32'), findsOneWidget);
    expect(find.text('Saletra amonowa'), findsNothing);
    await tap('RSM 32');
    expect(find.widgetWithText(TextFormField, '42,2'), findsOneWidget);
    // another type takes the fertiliser out of the form
    await tap('Mineralny płynny (np. RSM)');
    await tap('Obornik, pomiot');
    expect(find.text('RSM 32'), findsNothing);
    expect(find.widgetWithText(TextFormField, '42,2'), findsNothing);
    expect(tester.takeException(), isNull);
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

    await tap('Pola');
    await tester.tap(find.textContaining('rzepak · '));
    await tester.pumpAndSettle();
    await tap('+ Zapisz pracę');
    await tap('Dodaj nawożenie');
    await type('Nawóz', 'saletra');
    await type('Dawka kg/ha', '200');
    await type('Zawartość azotu (% N)', '34');
    await tester.pumpAndSettle();
    expect(find.text('68 kg N/ha · razem 408 kg N'), findsOneWidget);
    await tap('Zapisz nawożenie');
    await tap('Gotowe');
    expect(farm.fertilisations.single.nitrogenTotal, 408);
    expect(find.text('Nawożenie'), findsOneWidget);
    expect(find.textContaining('plan: 20.07.2027'), findsOneWidget);
    // a crop with a record cannot be removed
    expect(farm.canDeleteCrop(farm.crops.single), isFalse);
    expect(tester.takeException(), isNull);
  });
}
