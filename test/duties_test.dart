import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/duties.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/office/business.dart';
import 'package:miedza/domain/office/duties.dart';
import 'package:miedza/domain/records/field_work.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/ui/office/duties_page.dart';

void main() {
  test('a payment on a free day moves to the next working one', () {
    // 31 January 2027 is a Sunday, 1 May 2027 a Saturday
    expect(workingDay(DateTime(2027, 1, 31)), DateTime(2027, 2, 1));
    expect(workingDay(DateTime(2027, 5, 1)), DateTime(2027, 5, 4));
    expect(payments(2027).first.date, DateTime(2027, 2, 1));
    expect(payments(2027, krus: false), hasLength(4));
  });

  test('the round of the excise refund', () {
    final spring = nextExciseRound(DateTime(2026, 12, 31));
    expect((spring.year, spring.round), (2027, 1));
    expect(spring.from, DateTime(2026, 8));
    // 28 February 2027 is a Sunday
    expect(spring.closes, DateTime(2027, 3, 1));
    expect(nextExciseRound(DateTime(2027, 3, 2)).round, 2);
    expect(exciseLimit(10, 5, 20), 1100 + 200 + 80);
    expect(exciseLitres(900, 1000, 300), 700);
    expect(exciseLitres(900, 1000, 1200), 0);
  });

  test('the duties of the nitrates programme by size', () {
    expect(nitrogenDuties(9, 9), ['duty.n.small']);
    expect(nitrogenDuties(10, 0), ['duty.n.log', 'duty.n.plan']);
    expect(nitrogenDuties(120, 0), contains('duty.n.contracts'));
  });

  test('the last day of nitrogen depends on the fertiliser and the land', () {
    expect(nitrogenPeriodWarning(DateTime(2027, 10, 26)), 'late');
    expect(nitrogenPeriodWarning(DateTime(2027, 10, 31), solid: true), isNull);
    expect(
      nitrogenPeriodWarning(DateTime(2027, 11, 20), solid: true, grass: true),
      isNull,
    );
    expect(nitrogenPeriodWarning(DateTime(2027, 10, 31), grass: true), isNull);
  });

  Farm farm() {
    final f = Farm(Store.memory(), clock: () => DateTime(2027, 1, 12));
    f.saveParcel(const Parcel(id: 'p', number: '1', area: 1200));
    f.saveCrop(
      const Crop(
        id: 'c',
        name: 'żyto',
        season: 2027,
        parts: [CropPart('p', 1200)],
      ),
    );
    return f;
  }

  test('fuel is taken from the invoices and payments can be ticked off', () {
    final f = farm();
    f.savePaper(
      Paper(
        id: 'i',
        kind: PaperKind.invoice,
        date: DateTime(2026, 11, 3),
        lines: const [
          Line(
            name: 'ON',
            category: Category.fuel,
            quantity: 500,
            unit: 'l',
            value: 300000,
          ),
        ],
      ),
    );
    expect(f.fuelBought(DateTime(2026, 8), DateTime(2027, 1, 31)), 500);
    expect(f.dueDates.map((d) => d.key), contains('due.krus'));
    final first = payments(2027).first;
    f.setDone(first.id, true);
    expect(
      f.dueDates.where((d) => d.key == 'due.krus' && d.date == first.date),
      isEmpty,
    );
    f.savePolicy((
      id: 'x',
      kind: 'crops',
      name: 'pole',
      until: DateTime(2027, 7, 1),
      area: 700,
    ));
    expect(f.insured, (700, 1200));
    expect(f.dueDates.map((d) => d.key), contains('due.policy'));
  });

  testWidgets('both screens fit a phone', (tester) async {
    tester.view.physicalSize = const Size(360, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final f = farm();
    for (final page in [MoneyDutiesPage(farm: f), InspectionPage(farm: f)]) {
      await tester.pumpWidget(MaterialApp(home: page));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
