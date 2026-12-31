/// Hints from an hourly forecast: when to spray, and weather which favours the
/// late blight of potatoes. Hints only; the label and the field decide.
library;

import 'dart:convert';
import 'dart:math';

typedef Hour = ({
  DateTime time,
  double temperature,
  double humidity,
  double rain,
  double wind,
  double gusts,
});

/// The hours of an answer of Open-Meteo (wind in m/s).
List<Hour> parseForecast(String body) {
  final h = (jsonDecode(body) as Map)['hourly'] as Map;
  final time = h['time'] as List;
  double at(String key, int i) =>
      ((h[key] as List)[i] as num?)?.toDouble() ?? double.nan;
  return [
    for (var i = 0; i < time.length; i++)
      (
        time: DateTime.parse(time[i] as String),
        temperature: at('temperature_2m', i),
        humidity: at('relative_humidity_2m', i),
        rain: at('precipitation', i),
        wind: at('wind_speed_10m', i),
        gusts: at('wind_gusts_10m', i),
      ),
  ];
}

/// Delta T: dry minus wet bulb temperature (the formula of Stull).
double deltaT(double temperature, double humidity) {
  final t = temperature, h = humidity.clamp(1, 100).toDouble();
  final wet =
      t * atan(0.151977 * sqrt(h + 8.313659)) +
      atan(t + h) -
      atan(h - 1.676331) +
      0.00391838 * pow(h, 1.5) * atan(0.023101 * h) -
      4.686035;
  return t - wet;
}

/// What speaks against spraying in the hour [i], as ends of text keys. The
/// wind limit is that of the law: 4 m/s, or 5 m/s with a sprayer which lowers
/// the drift by 75%.
({List<String> no, List<String> care}) sprayHour(
  List<Hour> hours,
  int i, {
  bool lowDrift = false,
}) {
  final x = hours[i];
  final d = deltaT(x.temperature, x.humidity);
  return (
    no: [
      if (!(x.wind <= (lowDrift ? 5 : 4))) 'wind',
      // rain now or in the next two hours washes it off
      if (hours.skip(i).take(3).any((h) => !(h.rain < 0.1))) 'rain',
      if (!(x.temperature >= 5 && x.temperature <= 25)) 'temperature',
    ],
    care: [
      if (d < 2) 'wet',
      if (d > 8) 'dry',
      if (x.gusts > 7) 'gusts',
    ],
  );
}

/// Days which close two days in a row each with at least 10°C all day and six
/// hours of 90% humidity: the Hutton criteria of late blight.
List<DateTime> blightDays(List<Hour> hours) {
  final days = <DateTime, List<Hour>>{};
  for (final h in hours) {
    (days[DateTime(h.time.year, h.time.month, h.time.day)] ??= []).add(h);
  }
  bool good(List<Hour>? d) =>
      d != null &&
      d.length >= 20 &&
      d.every((h) => h.temperature >= 10) &&
      d.where((h) => h.humidity >= 90).length >= 6;
  return [
    for (final day in days.keys)
      if (good(days[day]) &&
          good(days[DateTime(day.year, day.month, day.day - 1)]))
        day,
  ]..sort();
}
