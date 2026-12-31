import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/ui/home/app.dart';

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

    await tap('Pola');
    await tap('Działkę');
    await type('Nr działki ewidencyjnej', '123/4');
    await type('Powierzchnia (ha)', '8');
    await tap('Dalej');
    await tap('Dalej');
    await tap('Zapisz');
    expect(find.text('Działka 123/4'), findsOneWidget);

    await tap('Uprawę');
    await type('Uprawa (np. pszenica ozima)', 'pszenica ozima');
    await type('ha', '9');
    await tap('Zapisz');
    expect(find.text('Więcej niż cała działka'), findsOneWidget);
    await type('ha', '4,20');
    await tap('Zapisz');
    expect(farm.crops.single.area, 420);
    expect(farm.crops.single.eppo, 'TRZAW');
    expect(farm.crops.single.plotLabel, 'A');

    await tap('Więcej');
    await tap('Więcej narzędzi');
    await tap('Ewidencja');
    await tap('Dodaj zabieg');
    await tap('Dalej');
    await type('Środek', 'Testowy');
    await type('Dawka', '1,5');
    await type('Karencja w dniach (z etykiety)', '35');
    await tap('Dalej');
    await tap('chwasty');
    await tap('Zapisz oprysk');
    expect(find.text('Sprawdź przed zapisem'), findsOneWidget);
    await tap('Zapisz mimo to');
    await tap('Gotowe');
    expect(farm.treatments.single.area, 420);
    expect(farm.treatments.single.eppo, 'TRZAW');
    // the recent product fills the next treatment with one tap
    await tap('Dodaj zabieg');
    await tap('Dalej');
    await tap('Testowy');
    expect(find.widgetWithText(TextFormField, '1,5'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    await tap('Pola');
    expect(
      find.textContaining('Karencja: zbiór od 17.05.2027'),
      findsOneWidget,
    );

    await tester.tap(find.textContaining('A · pszenica ozima ·'));
    await tester.pumpAndSettle();
    await tap('Zakończ uprawę');
    await tap('Zakończ uprawę');
    expect(find.text('Trwa karencja'), findsOneWidget);
    await tap('Zapisz');
    await tap('Gotowe');
    expect(farm.crops.single.ended, isTrue);
    // back from the card of the ended crop to the fields
    await tap('Wróć');
    expect(find.text('Brak upraw w tym sezonie'), findsOneWidget);

    await tap('Więcej');
    await tap('Więcej narzędzi');
    await tap('Zakończone uprawy');
    expect(find.textContaining('pszenica ozima · 4,20 ha'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
