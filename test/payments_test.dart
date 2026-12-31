import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/office/business.dart';
import 'package:miedza/ui/records/records_page.dart';

void main() {
  test('an unpaid purchase is a deadline until paid', () {
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 4, 12));
    Paper paper(DateTime? payBy) => Paper(
      id: 'd',
      kind: PaperKind.invoice,
      date: DateTime(2027, 4, 1),
      party: 'Sklep',
      payBy: payBy,
      lines: const [],
    );
    farm.savePaper(paper(DateTime(2027, 4, 20)));
    expect(farm.papers.single.payBy, DateTime(2027, 4, 20));
    expect(farm.dueDates.where((d) => d.key == 'due.pay'), hasLength(1));
    farm.savePaper(paper(null));
    expect(farm.dueDates.where((d) => d.key == 'due.pay'), isEmpty);
  });

  test('empty registers make no printout', () {
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 4, 12));
    final from = DateTime(2027), to = DateTime(2027, 12, 31);
    expect(fertiliserSections(farm, from, to), isEmpty);
    expect(animalSections(farm), isEmpty);
    expect(workSections(farm, from, to), isEmpty);
  });
}
