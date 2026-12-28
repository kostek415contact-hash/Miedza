import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/ui/app.dart';

void main() {
  testWidgets('add a parcel, a crop, then finish it', (tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 4, 12));
    await tester.pumpWidget(MiedzaApp(farm: farm));

    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text).last);
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    Future<void> type(String label, String value) =>
        tester.enterText(find.widgetWithText(TextFormField, label), value);

    await tap('Dodaj działkę');
    await type('Nr działki ewidencyjnej', '123/4');
    await type('Powierzchnia (ha)', '8');
    await tap('Zapisz');
    expect(find.text('Działka 123/4'), findsOneWidget);

    await tap('Dodaj uprawę');
    await type('Uprawa (np. pszenica ozima)', 'pszenica ozima');
    await type('ha', '9');
    await tap('Zapisz');
    expect(find.text('Więcej niż cała działka'), findsOneWidget);
    await type('ha', '4,20');
    await tap('Zapisz');
    expect(farm.crops.single.area, 420);
    expect(farm.crops.single.eppo, 'TRZAW');
    expect(farm.crops.single.plotLabel, 'A');

    await tap('A · pszenica ozima');
    await tap('Zakończ uprawę');
    await tap('Zakończ uprawę');
    expect(farm.crops.single.ended, isTrue);
    expect(find.text('Brak upraw w tym sezonie'), findsOneWidget);

    await tap('Historia');
    expect(find.textContaining('pszenica ozima · 4,20 ha'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
