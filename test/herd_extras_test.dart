import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/data/sync/sync.dart';
import 'package:miedza/domain/animals/animals.dart';
import 'package:miedza/domain/office/business.dart';
import 'package:miedza/domain/animals/herd.dart';
import 'package:miedza/domain/animals/herd_export.dart';
import 'package:miedza/domain/animals/vet.dart';
import 'package:miedza/ui/animals/animal_pages.dart';
import 'package:miedza/ui/animals/herd_extras.dart';
import 'package:miedza/ui/animals/herd_plan.dart';

void main() {
  test('terms of sheep and goats', () {
    AnimalEvent e(AnimalKind kind, {bool welfare = false}) => AnimalEvent(
      id: 'e',
      species: Species.sheep,
      kind: kind,
      date: DateTime(2026, 3, 2),
      welfare: welfare,
    );
    expect(e(AnimalKind.birth).reportBy, DateTime(2026, 8, 31));
    expect(e(AnimalKind.birth, welfare: true).reportBy, DateTime(2026, 4, 1));
    expect(e(AnimalKind.death).reportBy, DateTime(2026, 3, 9));
  });

  test('own numbers of days move the expected birth', () {
    final farm = Farm(Store.memory());
    final a = Animal(id: 'a', kind: HerdKind.ewe, bred: DateTime(2026, 1, 1));
    DateTime birth() => breedingPlan(
      a,
      DateTime(2026, 1, 2),
      farm.herdDays(Species.sheep),
    ).firstWhere((x) => x.what == 'calving').date;
    expect(birth(), addDays(a.bred!, 150));
    farm.saveHerdDays(Species.sheep, const HerdDays(heat: 17, pregnancy: 147));
    expect(birth(), addDays(a.bred!, 147));
    farm.saveHerdDays(Species.sheep, HerdDays.typical(Species.sheep));
    expect(birth(), addDays(a.bred!, 150));
    farm.store.close();
  });

  test('medicine and feed leave the warehouse', () {
    final farm = Farm(Store.memory());
    farm.saveTreating(
      Treating(
        id: 't',
        animal: 'a',
        date: DateTime(2026, 3, 1),
        what: 'x',
        drug: 'Lek',
        amount: 20,
      ),
    );
    farm.saveFeeding(
      Feeding(
        id: 'f',
        date: DateTime(2026, 3, 1),
        name: 'Śruta',
        quantity: 1,
        unit: 't',
      ),
    );
    final used = {for (final u in farm.used) u.key.category: u.quantity};
    expect(used[Category.medicine], closeTo(0.02, 1e-9));
    expect(used[Category.feed], 1000);
    farm.store.close();
  });

  test('pens of their own size, roles, register and export', () {
    final b = Building.fromJson(
      'b',
      const Building(
        id: 'b',
        name: 'Owczarnia',
        species: Species.sheep,
        pens: 3,
        penSize: 10,
        penSizes: {1: 4},
      ).toJson(),
    );
    expect([b.capacity('p0'), b.capacity('p1')], [10, 4]);
    expect(
      levelKinds('animals', Level.edit),
      containsAll(['herd_rule', 'feeding', 'v:feeding']),
    );
    expect(speciesOf('owce i kozy'), {Species.sheep, Species.goats});
    final csv = animalsCsv(
      [const Animal(id: 'x', kind: HerdKind.ewe, tag: 'PL1', name: '=a')],
      [b],
      ['Numer'],
      (k) => k,
    );
    expect(csv, contains("PL1;'=a;animal.sheep;herd.kind.ewe"));
  });

  testWidgets('screens of four species fit a phone', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory());
    farm.saveBuilding(
      const Building(id: 'b', name: 'Owczarnia', species: Species.sheep),
    );
    farm.saveAnimal(
      const Animal(id: 'x', kind: HerdKind.ewe, tag: 'PL1', building: 'b'),
    );
    for (final page in [
      AnimalsPage(farm: farm),
      AnimalForm(farm: farm),
      HerdDaysPage(farm: farm),
      FeedingPage(farm: farm),
      HerdPlanPage(farm: farm),
      BuildingForm(farm: farm, species: Species.sheep),
    ]) {
      await tester.pumpWidget(
        MaterialApp(key: ValueKey(page.runtimeType), home: page),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '${page.runtimeType}');
    }
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('form'),
        home: AnimalForm(farm: farm),
      ),
    );
    await tester.tap(find.text('Owce'));
    await tester.pumpAndSettle();
    expect(find.text('Matka objęta dobrostanem'), findsOneWidget);
    farm.store.close();
  });
}
