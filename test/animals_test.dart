import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/animals/animals.dart';
import 'package:miedza/ui/home/app.dart';

AnimalEvent event(
  AnimalKind kind,
  DateTime date, {
  Species species = Species.pigs,
  int count = 1,
  String tag = '',
  bool restricted = false,
  String id = 'x',
}) => AnimalEvent(
  id: id,
  species: species,
  kind: kind,
  date: date,
  count: count,
  tag: tag,
  restricted: restricted,
);

void main() {
  test('how long there is to report', () {
    final day = DateTime(2027, 3, 1); // a Monday
    expect(
      event(AnimalKind.birth, day, species: Species.cattle).reportBy,
      DateTime(2027, 3, 8),
    );
    expect(event(AnimalKind.birth, day).reportBy, DateTime(2027, 4, 7));
    expect(event(AnimalKind.sale, day).reportBy, DateTime(2027, 3, 8));
    expect(
      event(AnimalKind.sale, day, restricted: true).reportBy,
      DateTime(2027, 3, 3),
    );
    expect(event(AnimalKind.opening, day).reportBy, isNull);
  });

  test('a term ending on a free day moves on', () {
    expect(easter(2027), DateTime(2027, 3, 28));
    expect(workingDay(DateTime(2027, 3, 27)), DateTime(2027, 3, 30));
    expect(workingDay(DateTime(2026, 12, 31)), DateTime(2026, 12, 31));
    expect(workingDay(DateTime(2027, 1, 1)), DateTime(2027, 1, 4));
  });

  test('the herd follows from the events', () {
    final events = [
      event(AnimalKind.opening, DateTime(2027, 1, 1), count: 20),
      event(AnimalKind.death, DateTime(2027, 1, 5), count: 2),
      event(AnimalKind.census, DateTime(2027, 2, 1), count: 17),
      event(AnimalKind.birth, DateTime(2027, 2, 2), count: 10),
      event(
        AnimalKind.arrival,
        DateTime(2027, 1, 2),
        species: Species.cattle,
        tag: 'PL1',
      ),
      event(
        AnimalKind.opening,
        DateTime(2027, 1, 1),
        species: Species.cattle,
        tag: 'PL2',
      ),
      event(
        AnimalKind.sale,
        DateTime(2027, 3, 1),
        species: Species.cattle,
        tag: 'PL2',
      ),
    ];
    expect(pigsPresent(events), 27);
    expect(cattlePresent(events).keys, ['PL1']);
    expect(censusDue(events, 2027), [DateTime(2027, 12, 31)]);
  });

  test('ear tags', () {
    expect(tagLooksRight(cleanTag('pl 0051 2345 6789')), isTrue);
    expect(tagLooksRight('PL123'), isFalse);
    expect(tagLooksRight('DE0912345678'), isTrue);
  });

  test('unreported events and the census are dates to keep', () {
    final farm = Farm(Store.memory(), clock: () => DateTime(2026, 12, 28));
    farm.saveAnimalEvent(
      event(AnimalKind.opening, DateTime(2026, 7, 1), count: 5, id: 'a'),
    );
    final born = event(AnimalKind.sale, DateTime(2026, 8, 1), id: 'b');
    farm.saveAnimalEvent(born);
    final keys = farm.dueDates.map((d) => d.key).toList();
    expect(keys, contains('due.report'));
    expect(keys, contains('due.census'));
    farm.saveAnimalEvent(born.markReported(farm.today));
    expect(farm.dueDates.map((d) => d.key), isNot(contains('due.report')));
  });

  testWidgets('a calf is entered on a phone', (tester) async {
    tester.view.physicalSize = const Size(384, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 3, 1));
    await tester.pumpWidget(MiedzaApp(farm: farm));
    await tester.tap(find.text('Obora'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Więcej w oborze'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dodaj zdarzenie'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'PL005123456789');
    await tester.ensureVisible(find.text('Zapisz'));
    await tester.tap(find.text('Zapisz'));
    await tester.pumpAndSettle();
    expect(farm.animalEvents.single.tag, 'PL005123456789');
    await tester.tap(find.byTooltip('Więcej w oborze'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zgłoszenia · Do zrobienia: 1'));
    await tester.pumpAndSettle();
    expect(find.text('Pokaż dane do zgłoszenia'), findsOneWidget);
  });
}
