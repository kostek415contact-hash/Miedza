import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/imports/field_list_save.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/office/field_list.dart';
import 'package:miedza/l10n/strings.dart';

void main() {
  final titles = [for (var i = 1; i <= 14; i++) t('list.column$i')];
  List<String> row(
    String kind,
    String date, [
    String product = '',
    String dose = '',
  ]) => [
    '2026',
    '123456_2.0001.213/1',
    'E',
    date,
    '0.4',
    'Pszenica ozima',
    'główny',
    kind,
    'Czynność',
    product,
    dose,
    product.isEmpty ? '' : 'kg/ha',
    'E_WSG',
    '',
  ];

  test('rows become crops and entries, once', () {
    final wrong = <int>[];
    final rows = readFieldList([
      titles,
      row('Siew', '45948'),
      row('Nawożenie', '10.04.2026', 'Saletra amonowa 34%', '220'),
      row('Zbiór', '04.08.2026'),
      row('Coś', '04.08.2026'),
    ], wrong);
    expect(wrong, [5]);
    expect(rows.first.date, DateTime(2025, 10, 18));

    final farm = Farm(Store.memory(), clock: () => DateTime(2026, 12, 30));
    expect(saveFieldList(farm, rows), 3);
    expect(saveFieldList(farm, rows), 0);
    expect(farm.parcels.single.number, '213/1');
    final crop = farm.crops.single;
    expect(crop.sownOn, DateTime(2025, 10, 18));
    expect(crop.endedOn, DateTime(2026, 8, 4));
    expect(farm.worksOf(crop.id), hasLength(2));
    expect(farm.fertilisations.single.dose, '220');
    expect(farm.fertilisations.single.content, '34');
    expect(farm.declarations.single.schemes, hasLength(1));
  });

  test('another sheet is refused', () {
    expect(
      () => readFieldList([
        ['a', 'b'],
      ], []),
      throwsFormatException,
    );
  });
}
