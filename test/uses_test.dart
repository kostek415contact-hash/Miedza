import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/registers/register_asset.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/ui/records/treatment_form.dart';

void main() {
  testWidgets('a registered use fills the treatment', (tester) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    register = decodeRegister(
      File('assets/register.json.gz').readAsBytesSync(),
    );
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 4, 12));
    farm.saveParcel(const Parcel(id: 'p', number: '1', area: 500));
    farm.saveCrop(
      const Crop(
        id: 'c',
        name: 'Pszenica ozima',
        season: 2027,
        parts: [CropPart('p', 500)],
      ),
    );
    await tester.pumpWidget(MaterialApp(home: TreatmentForm(farm: farm)));
    await tester.tap(find.text('Dalej'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Środki z rejestru dla tej uprawy'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '3C-750');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('3C-750 ·').first);
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(TextFormField, 'R-16/2024 h.r.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextFormField, '2,0'), findsOneWidget);
    expect(find.text('Etykieta (PDF)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
