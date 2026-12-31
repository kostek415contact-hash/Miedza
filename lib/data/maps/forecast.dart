import 'dart:convert';

import '../../domain/fields/field_advice.dart';
import '../../domain/fields/geo.dart';
import '../sync/updater.dart';

Future<List<Hour>> _fetch(GeoPoint p) async => parseForecast(
  utf8.decode(
    await download(
      Uri.https('api.open-meteo.com', '/v1/forecast', {
        // about a kilometre is enough and says less about the farm
        'latitude': p.lat.toStringAsFixed(2),
        'longitude': p.lon.toStringAsFixed(2),
        'hourly':
            'temperature_2m,relative_humidity_2m,precipitation,'
            'wind_speed_10m,wind_gusts_10m',
        'wind_speed_unit': 'ms',
        'timezone': 'auto',
        'past_days': '7',
        'forecast_days': '4',
      }),
    ),
  ),
);

/// Two days back and four ahead. Replaceable in tests.
Future<List<Hour>> Function(GeoPoint place) fetchForecast = _fetch;
