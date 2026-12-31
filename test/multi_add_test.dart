import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/office/business.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/records/preset.dart';
import 'package:miedza/l10n/strings.dart';
import 'package:miedza/ui/money/documents_page.dart';
import 'package:miedza/ui/records/fertilisation_form.dart';
import 'package:miedza/ui/records/treatment_form.dart';

Farm _farm() {
  final farm = Farm(Store.memory());
  for (final (id, area) in [('a', 200), ('b', 300)]) {
    farm.saveParcel(Parcel(id: id, number: id, area: area));
    farm.saveCrop(
      Crop(
        id: 'c$id',
        name: 'Pszenica ozima',
        season: farm.season,
        parts: [CropPart(id, area)],
      ),
    );
  }
  return farm;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// A page long enough to build every field at once.
void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('a saved set fills a fertilisation for two crops', (
    tester,
  ) async {
    _tall(tester);
    final farm = _farm()
      ..savePreset(
        const Preset(
          id: 'p',
          form: 'fertilisation',
          name: 'Saletra wiosną',
          data: {
            'type': 'mineral',
            'name': 'Saletra',
            'dose': '200',
            'content': '34',
          },
        ),
      );
    await tester.pumpWidget(
      MaterialApp(
        home: FertilisationForm(farm: farm, cropId: 'ca'),
      ),
    );
    await _tap(tester, find.text('Saletra wiosną'));
    await _tap(tester, find.byType(FilterChip));
    await _tap(tester, find.widgetWithText(FilledButton, t('fert.save')));
    // a warning about the date may be asked, depending on the day of the year
    final yes = find.text(t('check.save'));
    if (yes.evaluate().isNotEmpty) await _tap(tester, yes);
    final saved = farm.fertilisations;
    expect(saved.map((f) => f.area).toSet(), {200, 300});
    expect(saved.map((f) => f.dose).toSet(), {'200'});
    expect(saved.map((f) => f.parcels).toSet(), {'a', 'b'});
  });

  testWidgets('one spray makes an entry for every picked crop', (tester) async {
    _tall(tester);
    final farm = _farm()
      ..savePreset(
        const Preset(
          id: 'p',
          form: 'treatment',
          name: 'T1 pszenica',
          data: {
            'reason': 'Chwasty',
            'products': [
              {'name': 'Środek', 'dose': '1', 'unit': 'l/ha'},
              {'name': 'Drugi', 'dose': '0,5', 'unit': 'l/ha'},
            ],
          },
        ),
      );
    await tester.pumpWidget(
      MaterialApp(
        home: TreatmentForm(farm: farm, cropId: 'ca'),
      ),
    );
    await _tap(tester, find.text('T1 pszenica'));
    await _tap(tester, find.byType(FilterChip));
    await _tap(tester, find.widgetWithText(FilledButton, t('treatment.save')));
    final yes = find.text(t('check.save'));
    if (yes.evaluate().isNotEmpty) await _tap(tester, yes);
    final saved = farm.treatments;
    expect(saved.map((x) => x.area).toSet(), {200, 300});
    expect(saved.every((x) => x.products.length == 2), isTrue);
  });

  test('a known seller: lines go where they went before', () {
    final farm = _farm()
      ..savePaper(
        Paper(
          id: 'd',
          kind: PaperKind.invoice,
          date: DateTime(2026, 5, 1),
          party: 'Agroma',
          lines: const [
            Line(name: 'Filtr', category: Category.machine, value: 10),
          ],
        ),
      );
    expect(
      lastLine(farm, 'filtr', 'agroma', sale: false)!.category,
      Category.machine,
    );
    expect(lastLine(farm, 'filtr', 'agroma', sale: true), isNull);
    expect(usualLine(farm, 'Agroma', sale: false)!.category, Category.machine);
    expect(usualLine(farm, 'Inny', sale: false), isNull);
  });
}
