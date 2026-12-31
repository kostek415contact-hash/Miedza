import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/duties.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/maps/forecast.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/office/business.dart';
import 'package:miedza/domain/fields/field_advice.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/ui/money/market_page.dart';
import 'package:miedza/ui/fields/spots_page.dart';
import 'package:miedza/ui/records/spray_window_page.dart';

List<Hour> _hours({
  double temperature = 15,
  double humidity = 70,
  double rain = 0,
  double wind = 2,
}) => [
  for (var i = 0; i < 6 * 24; i++)
    (
      time: DateTime(2027, 6, 1, 0).add(Duration(hours: i)),
      temperature: temperature,
      humidity: humidity,
      rain: rain,
      wind: wind,
      gusts: wind,
    ),
];

void main() {
  test('an answer of the forecast is read', () {
    final h = parseForecast(
      '{"hourly":{"time":["2027-06-01T05:00"],"temperature_2m":[12],'
      '"relative_humidity_2m":[80],"precipitation":[0],'
      '"wind_speed_10m":[3.5],"wind_gusts_10m":[null]}}',
    );
    expect(h.single.time.hour, 5);
    expect(h.single.wind, 3.5);
    expect(h.single.gusts.isNaN, isTrue);
  });

  test('the wind limit depends on the sprayer and rain ahead stops', () {
    expect(deltaT(20, 50), closeTo(6.3, 0.3));
    expect(sprayHour(_hours(wind: 4.5), 0).no, ['wind']);
    expect(sprayHour(_hours(wind: 4.5), 0, lowDrift: true).no, isEmpty);
    final h = _hours();
    h[2] = (
      time: h[2].time,
      temperature: 15,
      humidity: 70,
      rain: 1,
      wind: 2,
      gusts: 2,
    );
    expect(sprayHour(h, 0).no, ['rain']);
    expect(sprayHour(h, 3).no, isEmpty);
  });

  test('two warm humid days in a row favour late blight', () {
    expect(blightDays(_hours(humidity: 95)), hasLength(5));
    expect(blightDays(_hours(humidity: 80)), isEmpty);
    expect(blightDays(_hours(humidity: 95, temperature: 9)), isEmpty);
  });

  Farm farm() {
    final f = Farm(Store.memory(), clock: () => DateTime(2027, 6, 1));
    f.saveParcel(
      const Parcel(
        id: 'p',
        number: '1',
        area: 500,
        outline: 'POLYGON((17 52,17.003 52,17.003 52.002,17 52.002,17 52))',
      ),
    );
    f.saveCrop(
      const Crop(
        id: 'c',
        name: 'Ziemniak',
        season: 2027,
        variety: 'Irga',
        yieldPerHa: '35',
        parts: [CropPart('p', 500)],
      ),
    );
    f.savePaper(
      Paper(
        id: 's',
        kind: PaperKind.invoice,
        sale: true,
        party: 'Skup',
        date: DateTime(2027, 5, 1),
        payBy: DateTime(2027, 6, 10),
        lines: const [
          Line(
            name: 'Ziemniaki',
            category: Category.other,
            quantity: 2,
            unit: 't',
            value: 1600,
            cropId: 'c',
          ),
        ],
      ),
    );
    f.saveSpot((
      id: 'd',
      kind: 'game',
      date: DateTime(2027, 6, 1),
      parcelId: 'p',
      area: 20,
      lat: 52.001,
      lon: 17.001,
      note: 'dziki',
    ));
    return f;
  }

  test('a sale waits to be paid and game damage to be reported', () {
    final f = farm();
    expect(
      f.dueDates.map((d) => d.key),
      containsAll(['due.buyer', 'due.damage']),
    );
    f.setDone('paid-s', true);
    f.setDone('damage-d', true);
    final keys = f.dueDates.map((d) => d.key);
    expect(keys, isNot(contains('due.buyer')));
    expect(keys, isNot(contains('due.damage')));
    expect(salePrices(f.papers), {('Ziemniaki', 'kg'): 0.8});
  });

  testWidgets('the new screens fit a phone', (tester) async {
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final f = farm();
    final real = fetchForecast;
    fetchForecast = (_) async => _hours(humidity: 95);
    addTearDown(() => fetchForecast = real);
    for (final page in [
      SprayWindowPage(farm: f),
      SpotsPage(farm: f),
      SpotsPage(farm: f, damage: true),
      SpotForm(farm: f, damage: true),
      SalesPage(farm: f),
      ShoppingPage(farm: f),
      VarietiesPage(farm: f),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(home: page));
      await tester.pump(const Duration(seconds: 1));
      if (page is SprayWindowPage) {
        await tester.tap(find.byType(FilledButton));
        await tester.pump(const Duration(seconds: 1));
        expect(find.textContaining('Obejrzyj pole'), findsOneWidget);
      }
      expect(tester.takeException(), isNull, reason: '${page.runtimeType}');
    }
  });
}
