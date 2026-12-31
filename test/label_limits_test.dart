import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/office/checks.dart';
import 'package:miedza/domain/records/label_limits.dart';
import 'package:miedza/domain/records/treatment.dart';

void main() {
  const label = '''
Pszenica ozima, pszenżyto ozime
Mączniak prawdziwy zbóż i traw.
Maksymalna /zalecana dawka dla jednorazowego zastosowania: 0,5 l/ha
Termin stosowania: środek stosować wiosną.
Maksymalna liczba zabiegów w sezonie wegetacyjnym: 2
Odstęp między zabiegami: co najmniej 14 dni.
Zalecana ilość wody: 200-300 l/ha
Zalecane opryskiwanie: drobnokropliste.

Żyto ozime
Mączniak prawdziwy zbóż i traw, łamliwość źdźbła (ograniczenie).
Maksymalna /zalecana dawka dla jednorazowego zastosowania: 0,4 l/ha
Termin stosowania: od fazy widocznych 2 rozkrzewień do początku fazy
kłoszenia (BBCH 22-50).
Maksymalna liczba zabiegów w sezonie wegetacyjnym: 1
3
Odstęp między zabiegami: co najmniej 21 dni.
Zalecana ilość wody: 300 l/ha
ŚRODKI OSTROŻNOŚCI, OKRESY KARENCJI
''';

  test('the limits of the headed part are read', () {
    final rye = parseLabelLimits(label, 'żyto ozime');
    expect((rye.maxDose, rye.doseUnit), (0.4, 'l/ha'));
    expect((rye.maxCount, rye.intervalDays), (1, 21));
    expect((rye.waterFrom, rye.waterTo), (300, 300));
    final wheat = parseLabelLimits(label, 'Pszenica ozima');
    expect((wheat.maxDose, wheat.maxCount, wheat.intervalDays), (0.5, 2, 14));
    expect((wheat.waterFrom, wheat.waterTo), (200, 300));
    expect(parseLabelLimits(label, 'rzepak ozimy').isEmpty, isTrue);
  });

  test('breaking the limits of the label is reported', () {
    Treatment at(String id, DateTime date, {String dose = '0,4'}) => Treatment(
      id: id,
      cropId: 'c',
      date: date,
      area: 100,
      cropName: 'żyto ozime',
      parcels: '1',
      products: [
        UsedProduct(
          name: 'X',
          dose: dose,
          labelMaxDose: 0.4,
          labelDoseUnit: 'l/ha',
          maxPerSeason: 1,
          intervalDays: 21,
        ),
      ],
    );
    final keys = treatmentWarnings(
      at('b', DateTime(2027, 4, 10), dose: '0,5'),
      [at('a', DateTime(2027, 3, 28))],
      today: DateTime(2027, 4, 10),
    ).map((w) => w.key);
    expect(
      keys,
      containsAll(['check.over_label', 'check.too_many', 'check.too_soon']),
    );
  });
}
