import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/registers/register_asset.dart';
import 'package:miedza/domain/office/checks.dart';
import 'package:miedza/domain/records/treatment.dart';

void main() {
  final register = decodeRegister(
    File('assets/register.json.gz').readAsBytesSync(),
  );

  test('the built-in register is readable', () {
    expect(register.date, DateTime(2026, 12, 14));
    expect(register.products.length, greaterThan(2900));
    expect(register.uses.length, greaterThan(18000));
    final p = register.byName('3c-750')!;
    expect(p.permitNo, 'R-16/2024 h.r.');
    expect(register.search('3c-7').first, '3C-750');
    final use = register.usesFor('Pszenica ozima', product: p).first;
    expect(use.maxDose, (value: 2.0, unit: 'l/ha'));
  });

  test('the register warns about dose, crop and date', () {
    List<String> keys(String crop, String dose, DateTime date) => [
      for (final w in treatmentWarnings(
        Treatment(
          id: 'x',
          cropId: 'c',
          date: date,
          area: 100,
          cropName: crop,
          parcels: '1',
          eppo: 'TRZAW',
          products: [
            UsedProduct(
              name: '3C-750',
              permitNo: 'R-16/2024 h.r.',
              dose: dose,
              preHarvestDays: 0,
            ),
          ],
        ),
        const [],
        today: DateTime(2030),
        register: register,
      ))
        w.key,
    ];
    final date = DateTime(2027, 4, 1);
    expect(keys('pszenica ozima', '2,0', date), isEmpty);
    expect(keys('pszenica ozima', '3', date), ['check.over_max']);
    expect(keys('cebula', '1', date), ['check.crop_not_listed']);
    expect(keys('pszenica ozima', '1', DateTime(2029)), ['check.expired']);
  });
}
