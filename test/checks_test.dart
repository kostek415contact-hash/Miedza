import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/office/checks.dart';
import 'package:miedza/domain/records/treatment.dart';

Treatment treatment(String id, int day, String dose, {String permit = 'R'}) =>
    Treatment(
      id: id,
      cropId: 'c',
      date: DateTime(2027, 4, day),
      area: 100,
      products: [
        UsedProduct(name: 'A', dose: dose, permitNo: permit, preHarvestDays: 7),
      ],
      cropName: 'x',
      parcels: '1',
      eppo: 'TRZAW',
    );

void main() {
  test('times, stages and codes', () {
    expect(normalizeTime('630'), '06:30');
    expect(normalizeTime('18.05'), '18:05');
    expect(normalizeTime('7'), '07:00');
    expect(normalizeTime(''), '');
    expect(normalizeTime('2460'), isNull);
    expect(isBbch('31-32'), isTrue);
    expect(isBbch('3'), isFalse);
    expect(isEppo('TRZAW'), isTrue);
    expect(isEppo('TR'), isFalse);
  });

  test('warnings point at likely mistakes', () {
    List<String> keys(Treatment x, List<Treatment> others) => [
      for (final w in treatmentWarnings(
        x,
        others,
        today: DateTime(2027, 4, 12),
      ))
        w.key,
    ];
    final old = treatment('1', 1, '1,0');
    expect(keys(treatment('2', 10, '1,2'), [old]), isEmpty);
    expect(keys(treatment('2', 10, '10'), [old]), ['check.dose']);
    expect(keys(treatment('2', 1, '1'), [old]), ['check.duplicate']);
    expect(keys(treatment('1', 1, '1,0'), [old]), isEmpty); // editing
    expect(keys(treatment('2', 20, '1', permit: ''), []), [
      'check.future',
      'check.no_permit',
    ]);
  });
}
