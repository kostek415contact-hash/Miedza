import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/data/registers/vet_register.dart';
import 'package:miedza/domain/animals/animals.dart';
import 'package:miedza/domain/animals/herd.dart';
import 'package:miedza/domain/animals/vet.dart';
import 'package:miedza/ui/animals/herd_plan.dart';

Farm _farm() {
  final farm = Farm(Store.memory(), clock: () => DateTime(2026, 12, 29));
  farm.saveBuilding(
    const Building(
      id: 'o',
      name: 'Obora',
      species: Species.cattle,
      rows: 1,
      perRow: 3,
    ),
  );
  for (final (tag, place) in [('PL1', 's0-0'), ('PL2', 's0-1')]) {
    farm.saveAnimalEvent(
      AnimalEvent(
        id: 'open $tag',
        species: Species.cattle,
        kind: AnimalKind.opening,
        date: DateTime(2026, 1, 1),
        tag: tag,
        female: true,
      ),
    );
    farm.saveAnimal(
      Animal(
        id: tag,
        tag: tag,
        kind: HerdKind.cow,
        female: true,
        building: 'o',
        place: place,
      ),
    );
  }
  return farm;
}

void main() {
  setUp(() => fetchVetRegisterAtOnce = false);

  const csv =
      '"Nazwa Produktu Leczniczego"|"Rodzaj preparatu"|"Droga podania - Gatunek - Tkanka - Okres karencji"|"Moc"|"Postać farmaceutyczna"\n'
      '"Lek ""A"""|"Weterynaryjny"|"domięśniowo - bydło - tkanki jadalne - 35 dni; domięśniowo - bydło - mleko - 60 godzin; domięśniowo - świnia - tkanki jadalne - 27 dni"|"150 mg/ml"|"zawiesina"\n'
      '"Lek B"|"Weterynaryjny"|"dożylnie - bydło - mleko - nie stosować u krów"|""|"roztwór"\n'
      '"Lek C"|"Ludzki"|""|""|"tabletki"\n';

  test('withdrawal periods are read from the register', () {
    final products = vetProducts(
      csv,
      atLeast: 1,
    ).map((j) => VetProduct.fromJson(j)).toList();
    expect(products.map((p) => p.name), ['Lek "A"', 'Lek B']);
    expect(products.first.periods(Species.cattle), (
      meatDays: 35,
      milkHours: 60,
    ));
    expect(products.first.periods(Species.pigs), (
      meatDays: 27,
      milkHours: null,
    ));
    expect(products.last.periods(Species.cattle).milkHours, isNull);
    expect(() => vetProducts('"a"|"b"\n'), throwsFormatException);
  });

  test('breeding dates and periods after the last dose', () {
    final cow = Animal(id: 'x', kind: HerdKind.cow, bred: DateTime(2026, 4, 2));
    expect(
      breedingPlan(cow, DateTime(2026, 12, 29)).map((e) => (e.what, e.date)),
      [('calving', DateTime(2027, 1, 10))],
    );
    final x = Treating(
      id: 't',
      animal: 'x',
      date: DateTime(2026, 12, 29),
      what: 'a',
      days: 3,
      meatDays: 14,
      milkHours: 60,
    );
    expect(x.meatUntil, DateTime(2027, 1, 14));
    expect(x.milkUntil, DateTime(2027, 1, 3));
  });

  test('a sale leaves the register and can be taken back', () {
    final farm = _farm();
    Animal one() => farm.animals.firstWhere((a) => a.id == 'PL1');
    farm.removeAnimal(
      one(),
      AnimalEvent(
        id: 'sale',
        species: Species.cattle,
        kind: AnimalKind.sale,
        date: farm.today,
        tag: 'PL1',
      ),
    );
    expect(one().goneEvent, 'sale');
    expect(cattlePresent(farm.animalEvents).keys, ['PL2']);
    farm.returnAnimal(one());
    expect((one().goneEvent, one().place), ('', 's0-0'));
    expect(cattlePresent(farm.animalEvents).length, 2);
  });

  testWidgets('a move is confirmed, a taken stall swaps', (tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = _farm();
    String place(String id) => farm.animals.firstWhere((a) => a.id == id).place;
    await tester.pumpWidget(MaterialApp(home: HerdPlanPage(farm: farm)));
    Future<void> drag(String to) async {
      final g = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('animal PL1'))),
      );
      await tester.pump(const Duration(seconds: 1));
      await g.moveTo(tester.getCenter(find.byKey(ValueKey('place $to'))));
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();
    }

    await drag('s0-1');
    expect(find.text('Zamienić miejscami?'), findsOneWidget);
    await tester.tap(find.text('Anuluj'));
    await tester.pumpAndSettle();
    expect(place('PL1'), 's0-0');
    await drag('s0-1');
    await tester.tap(find.text('Potwierdź'));
    await tester.pumpAndSettle();
    expect((place('PL1'), place('PL2')), ('s0-1', 's0-0'));

    await tester.tap(find.byKey(const ValueKey('animal PL2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leczenie'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextFormField, 'Co dolega'));
    await tester.pumpAndSettle();
    expect(find.text('Zapalenie wymienia'), findsWidgets);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Co dolega'),
      'kulawizna',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Karencja na mięso (dni)'),
      '5',
    );
    await tester.tap(find.text('Zapisz leczenie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gotowe'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Mięso: karencja do 03.01.2027'),
      findsOneWidget,
    );
    expect(farm.treatings.single.animal, 'PL2');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a mouse drags at once; a free place takes a waiting animal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = _farm();
    farm.saveAnimal(
      const Animal(id: 'PL3', tag: 'PL3', kind: HerdKind.bull, female: false),
    );
    String place(String id) => farm.animals.firstWhere((a) => a.id == id).place;
    await tester.pumpWidget(MaterialApp(home: HerdPlanPage(farm: farm)));
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('animal PL1'))),
      kind: PointerDeviceKind.mouse,
    );
    await g.moveBy(const Offset(30, 0));
    await tester.pump();
    await g.moveTo(tester.getCenter(find.byKey(const ValueKey('place s0-2'))));
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Potwierdź'));
    await tester.pumpAndSettle();
    expect(place('PL1'), 's0-2');

    await tester.tap(find.byKey(const ValueKey('place s0-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'PL3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Potwierdź'));
    await tester.pumpAndSettle();
    expect(place('PL3'), 's0-0');
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
