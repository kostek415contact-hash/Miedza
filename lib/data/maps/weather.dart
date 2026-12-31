import 'dart:convert';
import 'dart:math';

import '../sync/updater.dart';

typedef Point = ({double lat, double lon});

/// A recent measurement of one IMGW station.
class Weather {
  const Weather({
    required this.station,
    required this.km,
    required this.time,
    this.temperature,
    this.wind,
  });

  final String station;
  final double km;

  /// Older of the two measurements, UTC.
  final DateTime time;
  final double? temperature;

  /// Average speed in m/s.
  final double? wind;
}

/// The first point of a WKT geometry in degrees, whichever order it uses.
Point? pointFromWkt(String wkt) {
  final m = RegExp(r'\(\s*(\d+\.\d+)\s+(\d+\.\d+)').firstMatch(wkt);
  if (m == null) return null;
  final a = double.parse(m[1]!), b = double.parse(m[2]!);
  // in Poland the latitude is always the larger of the two
  final lat = max(a, b), lon = min(a, b);
  return lat < 48 || lat > 56 || lon < 13 || lon > 25
      ? null
      : (lat: lat, lon: lon);
}

double _km(Point a, Point b) {
  const degree = 111.2;
  final y = (a.lat - b.lat) * degree;
  final x = (a.lon - b.lon) * degree * cos(a.lat * pi / 180);
  return sqrt(x * x + y * y);
}

/// The nearest station of the IMGW answer that measured both the temperature
/// and the wind within [maxAge] before [now].
Weather? nearestWeather(
  String body,
  Point at,
  DateTime now, {
  Duration maxAge = const Duration(minutes: 90),
}) {
  Weather? best;
  for (final s in (jsonDecode(body) as List).cast<Map<String, Object?>>()) {
    double? number(String key) => double.tryParse('${s[key] ?? ''}');
    DateTime? fresh(String key) {
      final t = DateTime.tryParse('${s[key] ?? ''}Z'); // IMGW gives UTC
      return t == null || now.toUtc().difference(t) > maxAge ? null : t;
    }

    final lat = number('lat'), lon = number('lon');
    final temperature = number('temperatura_powietrza');
    final wind = number('wiatr_srednia_predkosc');
    final t1 = fresh('temperatura_powietrza_data');
    final t2 = fresh('wiatr_srednia_predkosc_data');
    if (lat == null ||
        lon == null ||
        temperature == null ||
        wind == null ||
        t1 == null ||
        t2 == null) {
      continue;
    }
    final km = _km(at, (lat: lat, lon: lon));
    if (best == null || km < best.km) {
      best = Weather(
        station: '${s['nazwa_stacji']}',
        km: km,
        time: t1.isBefore(t2) ? t1 : t2,
        temperature: temperature,
        wind: wind,
      );
    }
  }
  return best;
}

/// Which of the two services failed, and how.
class WeatherError implements Exception {
  WeatherError(this.service, this.cause);

  /// "GUGiK" or "IMGW".
  final String service;
  final Object cause;
}

Future<T> _from<T>(String service, Uri uri, T Function(String) read) async {
  try {
    return read(utf8.decode(await download(uri)));
  } catch (e) {
    throw WeatherError(service, e);
  }
}

Future<Weather?> _fetch(String cadastralId) async {
  final parcel = await _from(
    'GUGiK',
    Uri.https('uldk.gugik.gov.pl', '/', {
      'request': 'GetParcelById',
      'id': cadastralId,
      'result': 'geom_wkt',
      'srid': '4326',
    }),
    (body) =>
        pointFromWkt(body) ??
        // the start of the answer says what the service did not like
        (throw FormatException(
          '$cadastralId: ${body.substring(0, min(80, body.length))}',
        )),
  );
  return _from(
    'IMGW',
    Uri.parse('https://danepubliczne.imgw.pl/api/data/meteo'),
    (body) => nearestWeather(body, parcel, DateTime.now()),
  );
}

/// The weather near a parcel now. Replaceable in tests.
Future<Weather?> Function(String cadastralId) fetchWeather = _fetch;
