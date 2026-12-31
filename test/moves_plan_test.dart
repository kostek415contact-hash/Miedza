import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/animals/animals.dart';
import 'package:miedza/domain/animals/herd.dart';
import 'package:miedza/l10n/strings.dart';
import 'package:miedza/ui/animals/herd_plan.dart';

void main() {
  testWidgets('a move is planned on the drawing and done later', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2026, 12, 31));
    farm.saveBuilding(
      const Building(
        id: 'b',
        name: 'Obora',
        species: Species.cattle,
        rows: 1,
        perRow: 4,
        pens: 0,
      ),
    );
    farm.saveAnimal(
      const Animal(
        id: 'a',
        kind: HerdKind.cow,
        name: 'Malina',
        building: 'b',
        place: 's0-0',
      ),
    );
    await tester.pumpWidget(MaterialApp(home: HerdPlanPage(farm: farm)));
    Finder place(String id) => find.byKey(ValueKey('place $id'));
    Animal cow() => farm.animals.single;

    await tester.tap(find.text(t('moves.on_plan_add')));
    await tester.pump();
    await tester.tap(find.text('Malina').first);
    await tester.pump();
    await tester.tap(place('s0-2'));
    await tester.pumpAndSettle();
    expect(cow().place, 's0-0');
    expect((cow().toBuilding, cow().toPlace), ('b', 's0-2'));
    expect(find.text(t('moves.on_plan', {'count': 1})), findsOneWidget);
    expect(tester.takeException(), isNull);

    // planning stays on until it is ended
    final end = find.byKey(const ValueKey('end planning'));
    await tester.tap(find.text('Malina').first);
    await tester.pump();
    await tester.tap(place('s0-3'));
    await tester.pumpAndSettle();
    expect((cow().place, cow().toPlace), ('s0-0', 's0-3'));
    expect(end, findsOneWidget);
    await tester.tap(end);
    await tester.pumpAndSettle();
    expect(end, findsNothing);

    // the entry of the list shows who and offers to finish it
    await tester.tap(find.textContaining('Malina ·'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('moves.done')));
    await tester.pumpAndSettle();
    expect((cow().place, cow().toBuilding), ('s0-3', ''));
  });
}
