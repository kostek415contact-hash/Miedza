import 'dart:math';

import 'package:xml/xml.dart';

import '../records/autofill.dart';
import '../fields/geo.dart';
import '../fields/models.dart';

/// What an application says about a parcel of the land register.
class DeclaredLand {
  const DeclaredLand({
    required this.area,
    this.province = '',
    this.county = '',
    this.commune = '',
    this.precinct = '',
  });

  /// All the farmed land on it.
  final Ares area;
  final String province, county, commune, precinct;
}

/// One agricultural parcel of the area-aid application.
class DeclaredParcel {
  const DeclaredParcel({
    required this.label,
    required this.area,
    required this.rings,
    this.crop = '',
    this.payments = const [],
    this.ecoSchemes = const [],
    this.parcelNumber = '',
    this.parcelId = '',
    this.border,
    this.land,
    this.catchCrop = '',
    this.excluded = '',
  });

  final DeclaredLand? land;

  /// The plants of the catch crop or undersowing, as declared.
  final String catchCrop;

  /// The ground of the parcel hatched on its map, WKT.
  final String excluded;

  /// The same crop, drawn anew.
  DeclaredParcel withRings(List<List<GeoPoint>> drawn) => DeclaredParcel(
    label: label,
    area: area,
    rings: drawn,
    crop: crop,
    payments: payments,
    ecoSchemes: ecoSchemes,
    parcelNumber: parcelNumber,
    parcelId: parcelId,
    border: border,
    land: land,
    catchCrop: catchCrop,
    excluded: excluded,
  );

  final String label;

  /// The cadastral parcel, when the document names it; [border] when the farm
  /// does not have its outline yet.
  final String parcelNumber, parcelId;
  final ParcelBorder? border;
  final Ares area;
  final List<List<GeoPoint>> rings;
  final String crop;
  final List<String> payments, ecoSchemes;

  String get outline => rings.isEmpty
      ? ''
      : 'MULTIPOLYGON(${rings.map((r) => '((${r.map((p) => '${p.lon.toStringAsFixed(7)} ${p.lat.toStringAsFixed(7)}').join(', ')}))').join(', ')})';

  /// A point to find the parcel it lies on: the mean of the first border.
  GeoPoint? get centre {
    if (rings.isEmpty) return null;
    final r = rings.first;
    return (
      lat: r.fold(0.0, (s, p) => s + p.lat) / r.length,
      lon: r.fold(0.0, (s, p) => s + p.lon) / r.length,
    );
  }
}

/// Reads the GML of declared crops which eWniosekPlus exports: elements
/// "uprawa" in EPSG:2180. Throws FormatException for any other file.
List<DeclaredParcel> readApplicationGml(String text) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(text.replaceFirst('\uFEFF', ''));
  } on XmlException {
    throw const FormatException('not XML');
  }
  final out = <DeclaredParcel>[];
  for (final feature in doc.descendantElements) {
    final fields = {for (final c in feature.childElements) c.localName: c};
    if (!fields.containsKey('oznaczenie_uprawy')) continue;
    String value(String name) => fields[name]?.innerText.trim() ?? '';
    // a list is written as repeated elements, nested ones or one with commas
    List<String> list(String name) => [
      for (final c in feature.childElements.where((c) => c.localName == name))
        for (final leaf in [c, ...c.descendantElements])
          if (leaf.childElements.isEmpty)
            ...leaf.innerText
                .split(RegExp(r'[,;]'))
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty),
    ];
    final crop = fields.entries
        .where(
          (e) =>
              e.key.contains('roslin') ||
              e.key.startsWith('nazwa_upr') ||
              e.key == 'uprawa',
        )
        .map((e) => e.value.innerText.trim())
        .firstOrNull;
    final hectares = double.tryParse(
      value('powierzchnia').replaceAll(',', '.'),
    );
    final rings = _rings(feature);
    final area = hectares != null
        ? (hectares * 100).round()
        : rings.isEmpty
        ? 0
        : _ares(rings);
    out.add(
      DeclaredParcel(
        label: value('oznaczenie_uprawy'),
        area: area,
        rings: rings,
        crop: crop ?? '',
        payments: list('lista_platnosci'),
        ecoSchemes: list('lista_ekoschematow'),
      ),
    );
  }
  if (out.isEmpty) throw const FormatException('no declared crops');
  return out..sort((a, b) => a.label.compareTo(b.label));
}

List<List<GeoPoint>> _rings(XmlElement feature) {
  final rings = <List<GeoPoint>>[];
  for (final e in feature.descendantElements) {
    if (e.localName != 'posList' && e.localName != 'coordinates') continue;
    final n = e.innerText
        .trim()
        .split(RegExp(e.localName == 'posList' ? r'\s+' : r'[\s,]+'))
        .map(double.tryParse)
        .toList();
    if (n.length < 6 || n.length.isOdd || n.contains(null)) continue;
    final srs = [
      e,
      ...e.ancestorElements,
    ].map((x) => x.getAttribute('srsName')).nonNulls.firstOrNull;
    // the long form of the name means northing first; if that does not land
    // in Poland, the other order is tried
    final northingFirst = srs?.startsWith('urn:') ?? false;
    for (final swap in [northingFirst, !northingFirst]) {
      final ring = [
        for (var i = 0; i < n.length; i += 2)
          fromPuwg92(n[swap ? i + 1 : i]!, n[swap ? i : i + 1]!),
      ];
      if (ring.every(_inPoland)) {
        rings.add(ring);
        break;
      }
    }
  }
  return rings;
}

bool _inPoland(GeoPoint p) =>
    p.lat > 48.9 && p.lat < 55 && p.lon > 14 && p.lon < 24.3;

/// Area of the first ring less none of the holes, for a file without areas.
Ares _ares(List<List<GeoPoint>> rings) {
  final r = rings.first;
  final k = cos(r.first.lat * pi / 180);
  var twice = 0.0;
  for (var i = 0, j = r.length - 1; i < r.length; j = i++) {
    twice +=
        (r[j].lon - r[i].lon) * k * (r[j].lat + r[i].lat - 2 * r.first.lat);
  }
  return (twice.abs() / 2 * 111320 * 111320 / 100).round();
}

/// PL-1992 (EPSG:2180) to WGS84.
GeoPoint fromPuwg92(double easting, double northing) =>
    _inverse(easting - 500000, northing + 5300000, 19, 0.9993);

/// A zone of PL-2000 (EPSG:2176 to 2179) to WGS84.
GeoPoint fromPuwg2000(double easting, double northing, int zone) =>
    _inverse(easting - zone * 1000000 - 500000, northing, zone * 3, 0.999923);

/// The inverse transverse Mercator on GRS80.
GeoPoint _inverse(double x, double y, num meridian, double k0) {
  const a = 6378137.0, f = 1 / 298.257222101;
  const e2 = f * (2 - f), ep2 = e2 / (1 - e2);
  final m = y / k0;
  final mu = m / (a * (1 - e2 / 4 - 3 * e2 * e2 / 64 - 5 * e2 * e2 * e2 / 256));
  final e1 = (1 - sqrt(1 - e2)) / (1 + sqrt(1 - e2));
  final phi =
      mu +
      (3 * e1 / 2 - 27 * pow(e1, 3) / 32) * sin(2 * mu) +
      (21 * e1 * e1 / 16 - 55 * pow(e1, 4) / 32) * sin(4 * mu) +
      (151 * pow(e1, 3) / 96) * sin(6 * mu);
  final c = ep2 * pow(cos(phi), 2);
  final t = pow(tan(phi), 2).toDouble();
  final s = 1 - e2 * pow(sin(phi), 2);
  final n = a / sqrt(s), r = a * (1 - e2) / pow(s, 1.5);
  final d = x / (n * k0);
  final lat =
      phi -
      (n * tan(phi) / r) *
          (d * d / 2 -
              (5 + 3 * t + 10 * c - 4 * c * c - 9 * ep2) * pow(d, 4) / 24 +
              (61 + 90 * t + 298 * c + 45 * t * t - 252 * ep2 - 3 * c * c) *
                  pow(d, 6) /
                  720);
  final lon =
      (d -
          (1 + 2 * t + c) * pow(d, 3) / 6 +
          (5 - 2 * c + 28 * t - 3 * c * c + 8 * ep2 + 24 * t * t) *
              pow(d, 5) /
              120) /
      cos(phi);
  return (lat: lat * 180 / pi, lon: meridian + lon * 180 / pi);
}

/// The border of one cadastral parcel saved from a map service: a polygon in
/// PL-2000, with nothing else in the file. Its name carries the identifier.
class ParcelBorder {
  const ParcelBorder({
    required this.number,
    required this.cadastralId,
    required this.area,
    required this.outline,
  });

  final String number;

  /// Empty when the name of the file is not an identifier.
  final String cadastralId;
  final Ares area;
  final String outline;
}

/// Throws FormatException for a file without a parcel border in PL-2000.
ParcelBorder readParcelGml(String text, String fileName) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(text.replaceFirst('\uFEFF', ''));
  } on XmlException {
    throw const FormatException('not XML');
  }
  for (final polygon in doc.descendantElements.where(
    (e) => e.localName == 'Polygon',
  )) {
    final srs = [
      polygon,
      ...polygon.descendantElements,
    ].map((e) => e.getAttribute('srsName')).nonNulls.firstOrNull;
    final code = int.tryParse(
      RegExp(r'21(7[6-9])$').firstMatch(srs ?? '')?[0] ?? '',
    );
    final list = polygon.descendantElements
        .where((e) => e.localName == 'posList')
        .firstOrNull;
    if (code == null || list == null) continue;
    final n = list.innerText
        .trim()
        .split(RegExp(r'\s+'))
        .map(double.tryParse)
        .toList();
    if (n.length < 6 || n.length.isOdd || n.contains(null)) continue;
    final zone = code - 2171;
    // the easting starts with the number of the zone, whichever comes first
    final swap = n[0]! ~/ 1000000 != zone;
    final flat = [
      for (var i = 0; i < n.length; i += 2)
        (n[swap ? i + 1 : i]!, n[swap ? i : i + 1]!),
    ];
    if (flat.any((p) => p.$1 ~/ 1000000 != zone)) continue;
    final ring = [for (final p in flat) fromPuwg2000(p.$1, p.$2, zone)];
    if (!ring.every(_inPoland)) continue;
    // flat coordinates are metres, so the area is exact
    final (x0, y0) = flat.first;
    var twice = 0.0;
    for (var i = 0, j = flat.length - 1; i < flat.length; j = i++) {
      twice +=
          (flat[j].$1 - x0) * (flat[i].$2 - y0) -
          (flat[i].$1 - x0) * (flat[j].$2 - y0);
    }
    var name = fileName.replaceFirst(
      RegExp(r'\.gml$', caseSensitive: false),
      '',
    );
    // a slash cannot stand in the name of a file
    name = name.replaceFirstMapped(
      RegExp(r'^(\d{6}_\d\.\d{4}\.(?:AR_\d+\.)?\d+)[_-](\d+)$'),
      (m) => '${m[1]}/${m[2]}',
    );
    final number = numberFromCadastralId(name);
    return ParcelBorder(
      number: number ?? name,
      cadastralId: number == null ? '' : name,
      area: (twice.abs() / 2 / 100).round(),
      outline:
          'MULTIPOLYGON(((${ring.map((p) => '${p.lon.toStringAsFixed(7)} ${p.lat.toStringAsFixed(7)}').join(', ')})))',
    );
  }
  throw const FormatException('no parcel border');
}
