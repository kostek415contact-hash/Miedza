/// What public services say about the place of the farm: weather warnings of
/// IMGW, drought of IUNG and the slopes from the terrain model of GUGiK.
library;

import 'dart:convert';
import 'dart:math';

import 'geo.dart';

/// The county (4 digits) and commune (7 digits) out of the id of a parcel,
/// e.g. "302807_2.0026.236".
({String county, String commune})? territory(String cadastralId) {
  final m = RegExp(r'^(\d{6})_(\d)').firstMatch(cadastralId.trim());
  if (m == null) return null;
  return (county: m[1]!.substring(0, 4), commune: '${m[1]}${m[2]}');
}

class Warning {
  const Warning({
    required this.event,
    required this.level,
    required this.from,
    required this.to,
    required this.text,
    this.probability = '',
  });

  final String event, level, probability, text;
  final DateTime from, to;
}

/// The warnings of the IMGW answer which touch one of [counties] and have not
/// ended. An answer which is not a list (no warnings at all) gives none.
List<Warning> parseWarnings(String body, Set<String> counties, DateTime now) {
  final data = jsonDecode(body);
  if (data is! List) return const [];
  final out = <Warning>[];
  for (final w in data.whereType<Map<String, Object?>>()) {
    final area = [for (final c in w['teryt'] as List? ?? const []) '$c'];
    if (!area.any(counties.contains)) continue;
    final from = DateTime.tryParse('${w['obowiazuje_od']}');
    final to = DateTime.tryParse('${w['obowiazuje_do']}');
    if (from == null || to == null || to.isBefore(now)) continue;
    out.add(
      Warning(
        event: '${w['nazwa_zdarzenia']}',
        level: '${w['stopien']}',
        probability: '${w['prawdopodobienstwo'] ?? ''}',
        from: from,
        to: to,
        text: '${w['tresc'] ?? ''}',
      ),
    );
  }
  return out..sort((a, b) => a.from.compareTo(b.from));
}

/// Drought of one crop on one soil category: the six-decade periods (1 to 14)
/// in which the threshold was passed.
typedef Drought = ({String crop, int category, List<int> periods});

/// The first day of a period: each starts ten days after the one before,
/// from 21 March.
DateTime periodStart(int year, int period) {
  final decade = period + 1; // period 1 starts in the third decade of March
  return DateTime(year, 3 + decade ~/ 3, 1 + 10 * (decade % 3));
}

DateTime periodEnd(int year, int period) {
  final start = periodStart(year, period);
  final next = DateTime(start.year, start.month + 2, start.day);
  return next.subtract(const Duration(days: 1));
}

/// The tables of a commune on the drought monitoring pages: one per soil
/// category, a crop a row, a sign a period, "+" where drought threatens.
/// Throws when the page holds no such table.
List<Drought> parseDrought(String html) {
  String plain(String s) => s
      .replaceAll(RegExp('<[^>]*>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final tables = RegExp(
    r'<table[\s\S]*?</table>',
    caseSensitive: false,
  ).allMatches(html);
  final out = <Drought>[];
  var category = 0;
  for (final table in tables) {
    final rows = <(String, List<String>)>[];
    for (final row in RegExp(
      r'<tr[\s\S]*?</tr>',
      caseSensitive: false,
    ).allMatches(table[0]!)) {
      final cells = [
        for (final c in RegExp(
          r'<t[dh][^>]*>([\s\S]*?)</t[dh]>',
          caseSensitive: false,
        ).allMatches(row[0]!))
          plain(c[1]!),
      ];
      if (cells.length < 15) continue;
      final signs = cells.sublist(cells.length - 14);
      if (!signs.every(const {'+', '-', '–', 'x', '*', '#'}.contains)) continue;
      rows.add((cells[cells.length - 15], signs));
    }
    if (rows.isEmpty) continue;
    category++;
    if (category > 4) break;
    for (final (crop, signs) in rows) {
      final periods = [
        for (var i = 0; i < signs.length; i++)
          if (signs[i] == '+') i + 1,
      ];
      if (periods.isNotEmpty) {
        out.add((crop: crop, category: category, periods: periods));
      }
    }
  }
  if (category == 0) throw const FormatException('no drought tables');
  return out;
}

/// WGS84 to the Polish plane system PUWG 1992 (EPSG:2180), in metres.
({double east, double north}) toPuwg1992(GeoPoint p) {
  const a = 6378137.0, f = 1 / 298.257222101, k0 = 0.9993, lon0 = 19.0;
  const e2 = f * (2 - f);
  const ep2 = e2 / (1 - e2);
  final lat = p.lat * pi / 180, dl = (p.lon - lon0) * pi / 180;
  final s = sin(lat), c = cos(lat);
  final n = a / sqrt(1 - e2 * s * s);
  final t = tan(lat) * tan(lat), cc = ep2 * c * c, aa = dl * c;
  final m =
      a *
      ((1 - e2 / 4 - 3 * e2 * e2 / 64 - 5 * e2 * e2 * e2 / 256) * lat -
          (3 * e2 / 8 + 3 * e2 * e2 / 32 + 45 * e2 * e2 * e2 / 1024) *
              sin(2 * lat) +
          (15 * e2 * e2 / 256 + 45 * e2 * e2 * e2 / 1024) * sin(4 * lat) -
          (35 * e2 * e2 * e2 / 3072) * sin(6 * lat));
  final x =
      k0 *
      n *
      (aa +
          (1 - t + cc) * pow(aa, 3) / 6 +
          (5 - 18 * t + t * t + 72 * cc - 58 * ep2) * pow(aa, 5) / 120);
  final y =
      k0 *
      (m +
          n *
              tan(lat) *
              (aa * aa / 2 +
                  (5 - t + 9 * cc + 4 * cc * cc) * pow(aa, 4) / 24 +
                  (61 - 58 * t + t * t + 600 * cc - 330 * ep2) *
                      pow(aa, 6) /
                      720));
  return (east: x + 500000, north: y - 5300000);
}

/// Points inside a parcel on a square grid, at most [limit], and the spacing.
(List<({int col, int row, GeoPoint at})>, double) slopeGrid(
  List<List<GeoPoint>> rings, {
  int limit = 150,
}) {
  final all = [for (final r in rings) ...r];
  if (all.isEmpty) return (const [], 0);
  final south = all.map((p) => p.lat).reduce(min);
  final north = all.map((p) => p.lat).reduce(max);
  final west = all.map((p) => p.lon).reduce(min);
  final east = all.map((p) => p.lon).reduce(max);
  const metre = 111320.0;
  final shrink = cos(south * pi / 180);
  for (var step = 10.0; ; step *= 1.25) {
    final points = <({int col, int row, GeoPoint at})>[];
    final dLat = step / metre, dLon = step / (metre * shrink);
    for (var row = 0; south + (row + 0.5) * dLat < north; row++) {
      for (var col = 0; west + (col + 0.5) * dLon < east; col++) {
        final GeoPoint p = (
          lat: south + (row + 0.5) * dLat,
          lon: west + (col + 0.5) * dLon,
        );
        if (insideOutline(p, rings)) points.add((col: col, row: row, at: p));
      }
      if (points.length > limit) break;
    }
    if (points.length <= limit) return (points, step);
  }
}

/// The slope of the ground in percent: how much it rises between neighbouring
/// points of the grid.
({double mean, double max, double low, double high})? slopes(
  Map<(int, int), double> heights,
  double step,
) {
  if (heights.length < 4 || step <= 0) return null;
  final found = <double>[];
  for (final MapEntry(key: (col, row), value: h) in heights.entries) {
    // at an edge of the parcel the neighbour on the other side tells
    final side = heights[(col + 1, row)] ?? heights[(col - 1, row)];
    final next = heights[(col, row + 1)] ?? heights[(col, row - 1)];
    if (side == null && next == null) continue;
    final dx = side == null ? 0.0 : (side - h) / step;
    final dy = next == null ? 0.0 : (next - h) / step;
    found.add(sqrt(dx * dx + dy * dy) * 100);
  }
  if (found.isEmpty) return null;
  found.sort();
  return (
    mean: found.fold(0.0, (a, b) => a + b) / found.length,
    // one odd point must not speak for the parcel
    max: found[((found.length - 1) * 0.95).round()],
    low: heights.values.reduce(min),
    high: heights.values.reduce(max),
  );
}

/// The heights in an answer of the terrain service, "x y h, x y h", keyed by
/// the plane coordinates rounded to metres.
Map<String, double> parseHeights(String body) => {
  for (final part in body.split(','))
    if (part.trim().split(RegExp(r'\s+')) case [final x, final y, final h])
      if ((double.tryParse(x), double.tryParse(y), double.tryParse(h)) case (
        final a?,
        final b?,
        final c?,
      ))
        '${a.round()} ${b.round()}': c,
};

/// Colours of the plant index, from bare ground to dense green; clouds grey.
const ndviScript = '''
//VERSION=3
function setup() {
  return { input: ["B04", "B08", "SCL", "dataMask"], output: { bands: 4 } };
}
function evaluatePixel(s) {
  if (s.SCL == 8 || s.SCL == 9 || s.SCL == 10 || s.SCL == 3)
    return [0.6, 0.6, 0.6, s.dataMask];
  var v = (s.B08 - s.B04) / (s.B08 + s.B04);
  var c = v < 0.2 ? [0.65, 0.33, 0.16]
    : v < 0.4 ? [0.93, 0.68, 0.25]
    : v < 0.6 ? [0.85, 0.89, 0.35]
    : v < 0.75 ? [0.40, 0.74, 0.30]
    : [0.04, 0.45, 0.18];
  return [c[0], c[1], c[2], s.dataMask];
}
''';

/// The box around the rings, west, south, east, north.
List<double> _box(List<List<GeoPoint>> rings) {
  final all = [for (final r in rings) ...r];
  return [
    all.map((p) => p.lon).reduce(min),
    all.map((p) => p.lat).reduce(min),
    all.map((p) => p.lon).reduce(max),
    all.map((p) => p.lat).reduce(max),
  ];
}

/// The rings as GeoJSON, so that nothing outside the parcel is painted.
Map<String, Object?> _geometry(List<List<GeoPoint>> rings) {
  List<List<double>> closed(List<GeoPoint> r) => [
    for (final p in [...r, r.first]) [p.lon, p.lat],
  ];
  final polygons = <List<List<List<double>>>>[];
  final outer = <List<GeoPoint>>[];
  for (final r in rings) {
    final i = outer.indexWhere((o) => insideOutline(r.first, [o]));
    if (i < 0) {
      outer.add(r);
      polygons.add([closed(r)]);
    } else {
      polygons[i].add(closed(r));
    }
  }
  return {'type': 'MultiPolygon', 'coordinates': polygons};
}

String _day(DateTime d) => d.toIso8601String().substring(0, 10);

Map<String, Object?> _range(DateTime from, DateTime to) => {
  'from': '${_day(from)}T00:00:00Z',
  'to': '${_day(to)}T23:59:59Z',
};

/// The question for the pictures taken of a parcel in the last [days].
Map<String, Object?> ndviSearch(
  List<List<GeoPoint>> rings,
  DateTime today, {
  int days = 90,
}) {
  final range = _range(today.subtract(Duration(days: days)), today);
  return {
    'collections': ['sentinel-2-l2a'],
    'bbox': _box(rings),
    'datetime': '${range['from']}/${range['to']}',
    'limit': 100,
  };
}

/// The day to show from the answer to [ndviSearch]: the newest with little
/// cloud, else the one with the least. Null when there is no picture at all.
({DateTime day, int cloud})? bestPicture(String body) {
  final found = <({DateTime day, int cloud})>[
    for (final f in (jsonDecode(body) as Map)['features'] as List? ?? const [])
      if ((f as Map)['properties'] case {'datetime': final String taken})
        (
          day: DateTime.parse(taken.substring(0, 10)),
          cloud: ((f['properties'] as Map)['eo:cloud_cover'] as num? ?? 100)
              .round(),
        ),
  ]..sort((a, b) => b.day.compareTo(a.day));
  if (found.isEmpty) return null;
  return found.where((f) => f.cloud <= 20).firstOrNull ??
      found.reduce((a, b) => b.cloud < a.cloud ? b : a);
}

/// The request for a picture of a parcel from the Sentinel-2 satellites taken
/// on [day].
Map<String, Object?> ndviRequest(List<List<GeoPoint>> rings, DateTime day) => {
  'input': {
    'bounds': {
      'bbox': _box(rings),
      'geometry': _geometry(rings),
      'properties': {'crs': 'http://www.opengis.net/def/crs/EPSG/0/4326'},
    },
    'data': [
      {
        'type': 'sentinel-2-l2a',
        'dataFilter': {
          'timeRange': _range(day, day),
          'mosaickingOrder': 'leastCC',
        },
      },
    ],
  },
  'output': {
    'width': 512,
    'height': 512,
    'responses': [
      {
        'identifier': 'default',
        'format': {'type': 'image/png'},
      },
    ],
  },
  'evalscript': ndviScript,
};
