import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/records/barcode.dart';
import 'package:miedza/domain/office/deadlines.dart';
import 'package:miedza/domain/animals/feed.dart';
import 'package:miedza/domain/fields/outside.dart';
import 'package:miedza/domain/office/schemes.dart';

void main() {
  test('a mix is weighed, loaded and counted down', () {
    const r = FeedRecipe(
      id: '1',
      name: 'opasy',
      mixerKg: 500,
      dailyKg: 100,
      parts: [(name: 'barley', percent: 60), (name: 'rape meal', percent: 40)],
    );
    expect(weigh(r, 300), [('barley', 180.0), ('rape meal', 120.0)]);
    expect(loads(1200, 500), [500, 500, 200]);
    expect(loads(1000, 500), [500, 500]);
    expect(blend(r, (n) => n == 'barley' ? 1.0 : 2.0), closeTo(1.4, 1e-9));
    expect(blend(r, (n) => n == 'barley' ? 1.0 : null), isNull);
    expect(daysLeft(r, (n) => n == 'barley' ? 600 : 200)!.days, 5);
    final back = FeedRecipe.fromData('1', 'opasy', r.toData());
    expect(back.parts, r.parts);
    expect(
      yearlyTonnes(
        {'cow': 10},
        {
          'cow': {Fodder.silage: 20},
        },
      )[Fodder.silage],
      73,
    );
  });

  test('codes and labels', () {
    expect(validCode('5901234123457'), isTrue);
    expect(validCode('5901234123458'), isFalse);
    expect(productCode('010590123412345717261231'), '5901234123457');
    expect(productCode(' 5901234123457 '), '5901234123457');
    const label =
        'ŚRODEK CHWASTOBÓJCZY  Mustang Forte 195 SE\n'
        'Dawka 0,8 l/ha. Zawartość netto: 5 l';
    expect(namesIn(label, ['Mustang', 'Mustang Forte 195 SE', 'Tang']), [
      'Mustang Forte 195 SE',
      'Mustang',
    ]);
    expect(packageSize(label), (5.0, 'l'));
  });

  test('warnings of the own county which have not ended', () {
    const body =
        '[{"nazwa_zdarzenia":"Silny wiatr","stopien":"1",'
        '"prawdopodobienstwo":"70","obowiazuje_od":"2026-12-31 00:00:00",'
        '"obowiazuje_do":"2026-12-31 11:00:00","tresc":"x","teryt":["3028"]},'
        '{"nazwa_zdarzenia":"Mgła","stopien":"1",'
        '"obowiazuje_od":"2026-12-30 00:00:00",'
        '"obowiazuje_do":"2026-12-30 11:00:00","teryt":["3028"]}]';
    final found = parseWarnings(body, {'3028'}, DateTime(2026, 12, 31, 1));
    expect(found.single.event, 'Silny wiatr');
    expect(parseWarnings(body, {'1465'}, DateTime(2026, 12, 31)), isEmpty);
    expect(
      parseWarnings('{"status":false}', {'3028'}, DateTime(2027)),
      isEmpty,
    );
    expect(territory('302807_2.0026.236'), (
      county: '3028',
      commune: '3028072',
    ));
  });

  test('drought tables', () {
    String row(String crop, String signs) =>
        '<tr><td>$crop</td>${signs.split('').map((s) => '<td> $s </td>').join()}</tr>';
    final html =
        '<table>${row('Zboża ozime', '++------------')}</table>'
        '<table>${row('Burak cukrowy', '##############')}'
        '${row('Zboża jare', '---+------xxxx')}</table>';
    final found = parseDrought(html);
    expect(found.first.periods, [1, 2]);
    expect(found.last, isA<Object>());
    expect(found.last.category, 2);
    expect(found.last.periods, [4]);
    expect(() => parseDrought('<p>brak</p>'), throwsFormatException);
    expect(periodStart(2027, 1), DateTime(2027, 3, 21));
    expect(periodStart(2027, 2), DateTime(2027, 4, 1));
    expect(periodEnd(2027, 14), DateTime(2027, 9, 30));
    expect(periodEnd(2027, 1), DateTime(2027, 5, 20));
  });

  test('plane coordinates and slopes', () {
    // on the central meridian the easting is the false one
    expect(toPuwg1992((lat: 52, lon: 19)).east, closeTo(500000, 0.01));
    final p = toPuwg1992((lat: 52.8, lon: 17.2));
    expect(p.east, inInclusiveRange(370000, 385000));
    expect(p.north, inInclusiveRange(545000, 560000));
    final heights = {
      for (var c = 0; c < 4; c++)
        for (var r = 0; r < 4; r++) (c, r): 100 + c * 1.0,
    };
    expect(slopes(heights, 20)!.mean, closeTo(5, 1e-6));
    expect(parseHeights('1.0 2.0 98.5,3.0 4.0 99'), {'1 2': 98.5, '3 4': 99.0});
  });

  test('a catch crop is followed from sowing to the free field', () {
    final found = deadlines(
      today: DateTime(2027, 6, 1),
      parcels: {'a': '236'},
      declarations: const [
        Declaration(
          season: 2027,
          parcelId: 'a',
          schemes: {EcoScheme.catchCrop, EcoScheme.straw},
        ),
      ],
      certificates: const [],
      soilTests: const [],
      fertilisations: const [],
      harvests: [(parcel: '236', season: 2027, date: DateTime(2027, 8, 3))],
    );
    final dates = {for (final d in found) d.key: d.date};
    expect(dates['due.catch_open'], DateTime(2027, 7, 1));
    expect(dates['due.catch_sow'], DateTime(2027, 10, 1));
    expect(dates['due.catch_free'], DateTime(2028, 2, 16));
    expect(dates['due.straw'], DateTime(2027, 8, 3));
  });

  test('a catch crop is followed from sowing to the free field', () {
    final found = deadlines(
      today: DateTime(2027, 6, 1),
      parcels: {'a': '236'},
      declarations: const [
        Declaration(
          season: 2027,
          parcelId: 'a',
          schemes: {EcoScheme.catchCrop, EcoScheme.straw},
        ),
      ],
      certificates: const [],
      soilTests: const [],
      fertilisations: const [],
      harvests: [(parcel: '236', season: 2027, date: DateTime(2027, 8, 3))],
    );
    final dates = {for (final d in found) d.key: d.date};
    expect(dates['due.catch_open'], DateTime(2027, 7, 1));
    expect(dates['due.catch_sow'], DateTime(2027, 10, 1));
    expect(dates['due.catch_free'], DateTime(2028, 2, 16));
    expect(dates['due.straw'], DateTime(2027, 8, 3));
  });
}
