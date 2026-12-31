import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/records/mix.dart';
import 'package:miedza/domain/records/pre_harvest.dart';

void main() {
  const label = '''
ŚRODKI OSTROŻNOŚCI, OKRESY KARENCJI I SZCZEGÓLNE WARUNKI STOSOWANIA
Okres od ostatniego zastosowania środka do dnia zbioru rośliny uprawnej (okres
karencji):
Pszenica ozima, pszenica jara, żyto – 42 dni.
Etykieta środka ochrony roślin Test - załącznik do zezwolenia MRiRW -2-
Burak cukrowy, burak pastewny – 28 dni.
Trawy nasienne – nie dotyczy.
Okres od ostatniego zastosowania środka na rośliny przeznaczone na paszę:
pszenica ozima – 90 dni.
''';

  test('the interval of the listed crop is read', () {
    expect(parsePreHarvest(label, 'Pszenica ozima')!.days, 42);
    expect(parsePreHarvest(label, 'żyto ozime')!.days, 42);
    expect(parsePreHarvest(label, 'burak cukrowy')!.days, 28);
    expect(
      parsePreHarvest(label, 'burak cukrowy')!.excerpt,
      'Burak cukrowy, burak pastewny – 28 dni',
    );
  });

  test('nothing is guessed for other crops', () {
    expect(parsePreHarvest(label, 'rzepak ozimy')!.days, isNull);
    expect(parsePreHarvest(label, 'pszenica')!.days, isNull);
    expect(parsePreHarvest(label, 'trawy nasienne')!.days, isNull);
    expect(parsePreHarvest('bez tej części', 'żyto'), isNull);
  });

  test('amounts for an area and tank fillings', () {
    expect(productAmount(0.6, 'l/ha', 850).value, closeTo(5.1, 1e-9));
    expect(productAmount(150, 'g/ha', 1000), (value: 1.5, unit: 'kg'));
    expect(formatNumber(5.1), '5,1');
    expect(formatNumber(1700), '1700');
    expect(tankFills(1700, 1000), (full: 1, rest: 700.0));
    expect(tankFills(1000, 1000), (full: 1, rest: 0.0));
  });
}
