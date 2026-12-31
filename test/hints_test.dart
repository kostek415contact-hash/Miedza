import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/records/field_work.dart';
import 'package:miedza/domain/records/hints.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/office/schemes.dart';
import 'package:miedza/ui/fields/end_crop_page.dart';
import 'package:miedza/ui/records/work_pages.dart';

const _parcel = Parcel(id: 'p', number: '7', area: 500, slope: true);

Farm _farm() {
  final farm = Farm(Store.memory(), clock: () => DateTime(2027, 8, 20));
  farm.saveParcel(_parcel);
  farm.saveParcel(const Parcel(id: 'q', number: '8', area: 300));
  for (final (id, parcel, area) in [('a', 'p', 500), ('b', 'q', 300)]) {
    farm.saveCrop(
      Crop(
        id: id,
        name: 'żyto $id',
        season: 2027,
        parts: [CropPart(parcel, area)],
      ),
    );
  }
  return farm;
}

void main() {
  List<Hint> run(Operation op, DateTime date, Set<EcoScheme> schemes) =>
      fieldHints(
        op: op,
        date: date,
        parcels: const [_parcel],
        declarations: [
          Declaration(season: 2027, parcelId: 'p', schemes: schemes),
        ],
      );

  test('reminders follow the operation, the date and what was declared', () {
    final ploughing = run(
      workOperation(WorkKind.ploughing),
      DateTime(2027, 8, 20),
      {EcoScheme.simplifiedTillage, EcoScheme.nutrientPlan},
    );
    expect(
      [for (final h in ploughing) (h.key, h.warning)],
      [
        ('scheme.simplifiedTillage', true),
        ('norm.gaec5', false),
        ('norm.gaec6', false),
      ],
    );
    final early = run(sprayOperation, DateTime(2027, 6, 1), {
      EcoScheme.pollinators,
    });
    expect(early.single.warning, isTrue);
    expect(
      run(sprayOperation, DateTime(2027, 10, 1), {EcoScheme.pollinators}),
      isEmpty,
    );
    // the catch crop of 2027 is still there in January 2028
    final winter = run(
      workOperation(WorkKind.cultivation),
      DateTime(2028, 1, 10),
      {EcoScheme.catchCrop, EcoScheme.fallow},
    );
    expect(winter.map((h) => h.key), ['scheme.catchCrop']);
  });

  testWidgets('one entry for two fields, hours shared by area', (tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = _farm();
    farm.saveWork(
      Work(
        id: 'old',
        cropId: 'a',
        kind: WorkKind.ploughing,
        date: DateTime(2026, 8, 1),
        done: true,
        machine: 'pług 4',
        depth: '22',
      ),
    );
    await tester.pumpWidget(MaterialApp(home: WorkForm(farm: farm)));
    await tester.ensureVisible(find.text('Pozostałe dane'));
    await tester.tap(find.text('Pozostałe dane'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'pług 4'), findsOneWidget);
    await tester.tap(find.text('żyto a'));
    await tester.tap(find.text('żyto b'));
    await tester.pumpAndSettle();
    expect(find.text('Razem: 8,00 ha'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Czas pracy łącznie (h)'),
      '4',
    );
    await tester.tap(find.text('Zapisz'));
    await tester.pumpAndSettle();
    expect(farm.worksOf('a').map((w) => w.hours), contains('2,5'));
    expect(farm.worksOf('b').single.hours, '1,5');
    expect(farm.worksOf('b').single.depth, '22');
  });

  testWidgets('a cut keeps the crop, the last harvest ends it', (tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = _farm();
    Crop a() => farm.crops.firstWhere((c) => c.id == 'a');
    Future<void> open() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          home: EndCropPage(farm: farm, crop: a()),
        ),
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Plon razem (t)'),
        '30',
      );
    }

    await open();
    await tester.tap(find.text('Pole wolne po zbiorze'));
    await tester.pump();
    await tester.tap(find.text('Zapisz zbiór'));
    await tester.pumpAndSettle();
    expect(a().ended, isFalse);
    expect(farm.worksOf('a').single.note, '30 t');

    await open();
    await tester.tap(find.text('Zakończ uprawę'));
    await tester.pumpAndSettle();
    expect((a().ended, a().yieldPerHa), (true, '6'));
  });
}
