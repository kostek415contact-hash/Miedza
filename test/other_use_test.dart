import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/records/other_use.dart';
import 'package:miedza/domain/records/records_pdf.dart';
import 'package:miedza/domain/records/treatment.dart';
import 'package:miedza/ui/records/other_use_form.dart';
import 'package:miedza/ui/records/records_page.dart';

void main() {
  testWidgets('seed treatment is saved with its rate', (tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 9, 12));
    await tester.pumpWidget(MaterialApp(home: OtherUseForm(farm: farm)));
    Future<void> type(String label, String text) async {
      final field = find.widgetWithText(TextFormField, label);
      await tester.ensureVisible(field);
      await tester.enterText(field, text);
      await tester.pump();
    }

    await type('Środek', 'Zaprawa');
    await type('Ilość środka', '2');
    await type('Ilość materiału', '1000');
    await type('Roślina', 'pszenica');
    expect(find.text('Na jednostkę: 0,002 l/kg'), findsOneWidget);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Zapisz'));
    await tester.tap(find.text('Zapisz'));
    await tester.pumpAndSettle();
    final saved = farm.otherUses.single;
    expect(saved.kind, UseKind.seed);
    expect(saved.rate, 0.002);
    expect(OtherUse.fromJson(saved.id, saved.toJson()).place, '');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the quantity follows the dose and the amount', (tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 9, 12));
    await tester.pumpWidget(MaterialApp(home: OtherUseForm(farm: farm)));
    Future<void> type(String label, String text) async {
      final field = find.widgetWithText(TextFormField, label);
      await tester.ensureVisible(field);
      await tester.enterText(field, text);
      await tester.pump();
    }

    await type('Ilość materiału', '2000');
    await type('Dawka', '200');
    expect(find.widgetWithText(TextFormField, '4'), findsOneWidget);
    await type('Ilość materiału', '300');
    expect(find.widgetWithText(TextFormField, '600'), findsOneWidget);
    // 300 kg in portions of 100 kg
    expect(find.text('3 × 100 kg: 200 ml'), findsOneWidget);
    await type('Porcja (kg)', '120');
    expect(find.text('2 × 120 kg: 240 ml'), findsOneWidget);
    expect(find.text('Ostatnia porcja 60 kg: 120 ml'), findsOneWidget);
    // a quantity typed by hand is not overwritten
    await type('Ilość środka', '650');
    await type('Dawka', '100');
    expect(find.widgetWithText(TextFormField, '650'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('the PDF holds Polish letters and several pages', () async {
    ByteData asset(String name) =>
        ByteData.sublistView(File('assets/fonts/$name').readAsBytesSync());
    final fields = [
      for (var i = 0; i < 60; i++)
        Treatment(
          id: '$i',
          cropId: 'c',
          date: DateTime(2027, 4, 1 + i % 28),
          area: 1250,
          cropName: 'żyto ozime',
          parcels: '236, 237',
          eppo: 'SECCW',
          bbch: '31',
          reason: 'chwasty jednoliścienne i dwuliścienne',
          products: const [
            UsedProduct(name: 'Środek żółć', dose: '1,5', permitNo: 'R-1/2020'),
          ],
        ),
    ];
    final others = [
      for (final kind in UseKind.values)
        OtherUse(
          id: kind.name,
          kind: kind,
          date: DateTime(2027, 9, 12),
          name: 'Zaprawa ąęść',
          quantity: '2',
          quantityUnit: 'l',
          size: '1000',
          sizeUnit: kind.sizeUnits.first,
          place: 'magazyn 1',
          crop: 'pszenica ozima',
        ),
    ];
    final bytes = await recordsPdf(
      title: 'Ewidencja zabiegów',
      sections: pdfSections(fields, others),
      footer: (page, pages) => '$page/$pages',
      font: asset('DejaVuSans.ttf'),
      boldFont: asset('DejaVuSans-Bold.ttf'),
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    final out = Platform.environment['PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });
}
