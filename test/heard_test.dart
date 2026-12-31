import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/assistant/command.dart';
import 'package:miedza/domain/records/field_work.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/ui/assistant/heard_page.dart';
import 'package:miedza/ui/common/stage.dart';
import 'package:miedza/ui/records/treatment_form.dart';

Farm _farm() {
  final farm = Farm(Store.memory(), clock: () => DateTime(2027, 4, 12));
  farm.saveParcel(const Parcel(id: 'p', number: '1', area: 900));
  for (final (id, name) in [('a', 'Pszenica ozima'), ('b', 'Rzepak ozimy')]) {
    farm.saveCrop(
      Crop(id: id, name: name, season: 2027, parts: [CropPart('p', 400)]),
    );
  }
  return farm;
}

Future<void> _open(WidgetTester tester, Farm farm, Object choice, String said) {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  return tester.pumpWidget(
    MaterialApp(
      home: HeardPage(farm: farm, choice: choice, sentence: said),
    ),
  );
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  test('the day, the amount and the names in a sentence', () {
    final today = DateTime(2027, 4, 1);
    const days = {
      -1: ['wczoraj'],
      -2: ['przedwczoraj'],
    };
    expect(dayOf('Orałem wczoraj', today, days), DateTime(2027, 3, 31));
    expect(dayOf('przedwczoraj siałem', today, days), DateTime(2027, 3, 30));
    expect(dayOf('siałem', today, days), isNull);
    const units = ['l', 'litr*', 'kg'];
    expect(amountOf('dałem 1,5 litra na T1', units), '1,5');
    expect(amountOf('posypałem 200kg saletry', units), '200');
    expect(amountOf('zaorałem pole 12 pod lnem', units), isNull);
    List<String> said(String s) => mentioned(s, [
      'Pszenica ozima',
      'Pszenica jara',
      'Rzepak ozimy',
    ], (n) => n);
    expect(said('opryskałem rzepak'), ['Rzepak ozimy']);
    expect(said('opryskałem pszenicę'), ['Pszenica ozima', 'Pszenica jara']);
    expect(said('pszenicę jarą'), ['Pszenica jara']);
    expect(said('zaorałem'), isEmpty);
  });

  test('the steps of the buttons', () {
    expect(NumberStep.next('', 1), '0,1');
    expect(NumberStep.next('1', -1), '0,9');
    expect(NumberStep.next('1,5', 1), '2');
    expect(NumberStep.next('200', 1), '210');
    expect(NumberStep.next('200', -1), '195');
    expect(NumberStep.next('0', -1), '0');
  });

  testWidgets('a ploughing is saved from what was said, and taken back', (
    tester,
  ) async {
    final farm = _farm();
    await _open(tester, farm, WorkKind.ploughing, 'Zaorałem wczoraj rzepak');
    await _tap(tester, 'Tak, zapisz');
    final work = farm.worksOf('b').single;
    expect(work.date, DateTime(2027, 4, 11));
    expect(work.done, isTrue);
    expect(find.text('Orka · Rzepak ozimy'), findsOneWidget);
    await _tap(tester, 'Cofnij');
    expect(farm.worksOf('b'), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a spraying goes on to its form, filled in', (tester) async {
    final farm = _farm();
    await _open(tester, farm, 'spray', 'opryskałem pszenicę 1,5 litra');
    expect(find.text('Razem: 6'), findsOneWidget);
    await _tap(tester, 'Tak, dalej');
    final form = tester.widget<TreatmentForm>(find.byType(TreatmentForm));
    expect(form.cropId, 'a');
    await _tap(tester, 'Dalej');
    expect(find.widgetWithText(TextFormField, '1,5'), findsOneWidget);
    expect(farm.treatments, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
