import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/office/deadlines.dart';
import 'package:miedza/domain/records/field_work.dart';
import 'package:miedza/domain/animals/herd.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/office/schemes.dart';
import 'package:miedza/ui/animals/animal_pages.dart';
import 'package:miedza/ui/animals/animal_tiles.dart';
import 'package:miedza/ui/office/deadline_pages.dart';
import 'package:miedza/ui/home/today_card.dart';

void main() {
  test('deadlines are filtered by topic and time', () {
    final today = DateTime(2026, 5, 10);
    final report = Deadline(DateTime(2026, 5, 8), 'due.report');
    final grass = Deadline(DateTime(2026, 5, 20), 'due.grass_start');
    final service = Deadline(DateTime(2026, 9, 1), 'due.service');
    bool shows(Deadline d, String f) => inFilter(d, f, today);
    expect(shows(report, 'animals'), isTrue);
    expect(shows(report, 'passed'), isTrue);
    expect(shows(report, 'soon'), isFalse);
    expect(shows(grass, 'fields'), isTrue);
    expect(shows(grass, 'soon'), isTrue);
    expect(shows(service, 'machines'), isTrue);
    expect(shows(service, 'fields'), isFalse);
  });

  testWidgets('works of the week and animals to watch are listed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory());
    farm.saveParcel(const Parcel(id: 'p', number: '1', area: 345));
    farm.saveCrop(
      Crop(
        id: 'c',
        name: 'Pszenica',
        season: farm.season,
        parts: const [CropPart('p', 345)],
      ),
    );
    for (final (id, days) in [('near', 2), ('far', 30)]) {
      farm.saveWork(
        Work(
          id: id,
          cropId: 'c',
          kind: WorkKind.other,
          date: addDays(farm.today, days),
          done: false,
        ),
      );
    }
    farm.saveAnimal(
      Animal(
        id: 'PL1',
        tag: 'PL1',
        kind: HerdKind.cow,
        heat: addDays(farm.today, -18),
      ),
    );
    expect(todayTasks(farm).where((x) => x.work), hasLength(1));
    final heat = animalGroups(farm).firstWhere((g) => g.key == 'heat');
    expect(heat.animals.single.id, 'PL1');

    await tester.pumpWidget(MaterialApp(home: AnimalsPage(farm: farm)));
    await tester.tap(find.text('Więcej w rejestrze'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ruja w 7 dni'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ruja w 7 dni'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'PL1'), findsWidgets);

    farm.saveDeclaration(
      Declaration(
        season: farm.season,
        parcelId: 'p',
        schemes: {EcoScheme.values.first},
      ),
    );
    await tester.pumpWidget(MaterialApp(home: SchemesPage(farm: farm)));
    await tester.pumpAndSettle();
    expect(find.text('Zadeklarowane w tym sezonie'), findsOneWidget);
    expect(tester.takeException(), isNull);
    farm.store.close();
  });
}
