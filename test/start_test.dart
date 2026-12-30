import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/domain/field_work.dart';
import 'package:miedza/ui/app.dart';
import 'package:miedza/ui/start_page.dart';
import 'package:miedza/ui/treatment_form.dart';

void main() {
  test('a sentence points at the right form', () {
    const said = <String, Object?>{
      'Opryskałem pszenicę': 'spray',
      'rozsiałem saletrę na łące': 'fertilisation',
      'Zasiałem jęczmień za łąką': WorkKind.sowing,
      'zaorałem pod lasem': WorkKind.ploughing,
      'skosiłem łąkę': WorkKind.mowing,
      'zebrałem pszenicę': WorkKind.harvest,
      'Malina dostała lek': 'animal',
      'zdjęcie paragonu': 'paper',
      'zrób zdjęcie pola': 'photo',
      'oraz siano': null,
      '': null,
    };
    for (final e in said.entries) {
      expect(spokenEntry(e.key), e.value, reason: e.key);
    }
  });

  testWidgets('start leads to the works, the barn and back', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 4, 12));
    await tester.pumpWidget(MiedzaApp(farm: farm));
    await tester.pumpAndSettle();
    expect(find.text('Co dziś robisz?'), findsOneWidget);
    expect(tester.takeException(), isNull);

    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text).last);
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await tap('Powiedz');
    await tester.enterText(find.byType(TextField), 'opryskałem pszenicę');
    await tester.pumpAndSettle();
    await tap('Otwórz: oprysk');
    expect(find.byType(TreatmentForm), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();

    await tap('Obora');
    await tap('Wróć');
    await tap('Magazyn');
    await tap('Wróć');
    await tap('Więcej');
    await tap('Pola i płodozmian');
    await tap('Pola');
    expect(find.text('Dodaj działkę'), findsOneWidget);
    // the system button goes the same way as ours
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Pola i płodozmian'), findsOneWidget);
    await tap('Wróć');
    expect(find.text('Co dziś robisz?'), findsOneWidget);
    expect(tester.takeException(), isNull);
    farm.store.close();
  });

  testWidgets('an account without money has no stock button', (tester) async {
    final farm = Farm(Store.memory());
    farm.store.setLocal('role', 'viewer');
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MiedzaApp(farm: farm));
    await tester.pumpAndSettle();
    expect(find.text('Magazyn'), findsNothing);
    expect(find.text('Powiedz'), findsNothing);
    expect(find.text('Obora'), findsOneWidget);
    farm.store.close();
  });
}
