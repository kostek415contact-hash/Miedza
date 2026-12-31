import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/maps/weather.dart';

void main() {
  String station(String name, String lon, String lat, String time) =>
      '{"nazwa_stacji":"$name","lon":"$lon","lat":"$lat",'
      '"temperatura_powietrza":"3.1","temperatura_powietrza_data":"$time",'
      '"wiatr_srednia_predkosc":"4","wiatr_srednia_predkosc_data":"$time"}';

  test('the nearest station with fresh data is chosen', () {
    final body =
        '[${station('STARA', '17.2', '52.8', '2027-04-12 01:00:00')},'
        '${station('BLISKA', '17.3', '52.9', '2027-04-12 09:40:00')},'
        '${station('DALEKA', '23.5', '51.5', '2027-04-12 09:40:00')},'
        '{"nazwa_stacji":"PUSTA","lon":"17.2","lat":"52.8",'
        '"temperatura_powietrza":null}]';
    final found = nearestWeather(body, (
      lat: 52.8,
      lon: 17.2,
    ), DateTime.utc(2027, 4, 12, 10))!;
    expect(found.station, 'BLISKA');
    expect(found.km, closeTo(13, 1));
    expect(found.wind, 4);
  });

  test('a point is read in either order, in Poland only', () {
    const expected = (lat: 52.81, lon: 17.19);
    expect(pointFromWkt('0\nSRID=4326;POLYGON((17.19 52.81,…'), expected);
    expect(pointFromWkt('POLYGON((52.81 17.19))'), expected);
    expect(pointFromWkt('-1 brak wyników'), isNull);
  });
}
