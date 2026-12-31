import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/system/accounts.dart';
import 'package:miedza/domain/office/business.dart';
import 'package:miedza/domain/records/field_work.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/ui/money/document_form.dart';
import 'package:miedza/ui/money/documents_page.dart';
import 'package:miedza/ui/records/machines_page.dart';
import 'package:miedza/ui/fields/photo_pages.dart';
import 'package:miedza/ui/money/profit_page.dart';
import 'package:miedza/ui/money/warehouse_page.dart';

Crop crop(String id, int area, [List<String> origin = const []]) => Crop(
  id: id,
  name: 'Pszenica',
  season: 2026,
  parts: [CropPart('p', area)],
  origin: origin,
);

Paper paper(int day, List<Line> lines, {PaperKind? kind, bool sale = false}) =>
    Paper(
      id: 'd$day$sale',
      kind: kind ?? PaperKind.invoice,
      date: DateTime(2026, 3, day),
      sale: sale,
      lines: lines,
    );

const urea = Line(
  name: 'Mocznik',
  category: Category.fertiliser,
  quantity: 1,
  unit: 't',
  value: 2000,
);

Use use(int day, double kg, [String cropId = 'a']) => (
  key: itemKey(Category.fertiliser, 'mocznik', 'kg'),
  quantity: kg,
  date: DateTime(2026, 3, day),
  cropId: cropId,
);

void main() {
  test('stock is what was bought less what was used since', () {
    final s = warehouse(
      [
        paper(10, [urea]),
      ],
      [use(5, 100), use(12, 300)],
    ).single;
    // the use from before the first invoice is not followed
    expect(s.quantity, 700);
    expect(s.price, 2);
    expect(s.value, 1400);
  });

  test('a count replaces what came before it', () {
    final s = warehouse(
      [
        paper(10, [urea]),
        paper(20, const [
          Line(name: 'mocznik', category: Category.fertiliser, quantity: 50),
        ], kind: PaperKind.count),
      ],
      [use(12, 300), use(25, 20)],
    ).single;
    expect(s.quantity, 30);
    expect(s.price, 2);
  });

  test('costs follow a split crop by area, once', () {
    final results = cropResults(
      crops: [
        crop('a', 300, const []),
        crop('b', 100, const ['a']),
      ],
      papers: [
        paper(10, [urea]),
        paper(11, const [
          Line(
            name: 'Kombajn',
            category: Category.service,
            value: 400,
            cropId: 'a',
          ),
        ]),
        paper(12, const [
          Line(
            name: 'ziarno',
            category: Category.other,
            value: 800,
            cropId: 'b',
          ),
        ], sale: true),
      ],
      used: [use(15, 400)],
    );
    expect(results['a']!.material, 600);
    expect(results['b']!.material, 200);
    expect(results['a']!.direct + results['b']!.direct, 400);
    expect(results['b']!.income, 800);
    expect(results['b']!.result, 800 - 200 - 100);
  });

  test('sowing takes seed named after the crop', () {
    final out = uses(
      treatments: const [],
      fertilisations: const [],
      otherUses: const [],
      crops: [crop('a', 250)],
      works: [
        Work(
          id: 'w',
          cropId: 'a',
          kind: WorkKind.sowing,
          date: DateTime(2026, 3, 1),
          done: true,
          rate: '180',
        ),
      ],
    );
    expect(out.single.quantity, 450);
    expect(out.single.key.category, Category.seed);
  });

  testWidgets('a document, its stock and the other pages', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2026, 3, 20));
    farm.saveCrop(crop('a', 300));
    farm.savePaper(paper(10, [urea]));
    farm.saveMachine(
      Machine(id: 'm', name: 'Ursus C-360', inspection: DateTime(2026, 4, 1)),
    );
    farm.saveNote(Note(id: 'n', date: DateTime(2026, 3, 19), text: 'Kret'));
    expect(farm.dueDates.map((d) => d.key), contains('due.inspection'));
    for (final (page, text) in <(Widget, String)>[
      (DocumentsPage(farm: farm), 'Mocznik'),
      (WarehousePage(farm: farm), '1000 kg'),
      (ProfitPage(farm: farm), 'Wynik na 1 ha'),
      (MachinesPage(farm: farm), 'Ursus C-360'),
      (PhotosPage(farm: farm), 'Kret'),
    ]) {
      await tester.pumpWidget(MaterialApp(home: page));
      await tester.pumpAndSettle();
      expect(find.textContaining(text), findsWidgets);
      expect(tester.takeException(), isNull);
    }
    // a new line is typed into the dialog and saved
    await tester.pumpWidget(MaterialApp(home: DocumentForm(farm: farm)));
    await tester.ensureVisible(find.text('Dodaj pozycję'));
    await tester.tap(find.text('Dodaj pozycję'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nazwa'), 'Fungicyd');
    await tester.enterText(find.widgetWithText(TextField, 'Ilość'), '5');
    await tester.enterText(
      find.widgetWithText(TextField, 'Wartość (zł)'),
      '250,50',
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Zapisz'));
    await tester.tap(find.widgetWithText(FilledButton, 'Zapisz'));
    await tester.pumpAndSettle();
    expect(
      farm.papers.expand((p) => p.lines).map((l) => l.value),
      contains(250.5),
    );
    expect(tester.takeException(), isNull);
  });
}
