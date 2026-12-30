/// Land classes of a parcel as the register of land and buildings lists them.
library;

import 'dart:math';

import 'geo.dart';

/// The classes of several parcels as one text, each named once.
String joinSoil(Iterable<String> all) => {
  for (final soil in all)
    for (final item in soil.split(RegExp(r'[,;|\n]')))
      if (item.trim().isNotEmpty) item.trim(),
}.join(', ');

/// Reads the list of classes out of an answer of the register to a question
/// about the parcel [id]: an HTML table with Polish headings, or XML.
/// Empty when there is none or the answer is about another parcel.
String parseLandClasses(String body, String id) {
  final about = _value(body, r'ID_DZIALKI|Identyfikator dzia[^<"]{1,3}ki');
  if (about.isNotEmpty && about != id) return '';
  return joinSoil([_value(body, r'Oznaczenie konturu|KLASOUZYTKI(?:_EGIB)?')]);
}

/// The first text that follows the name of an attribute, markup left out.
String _value(String body, String name) {
  final at = RegExp(name, caseSensitive: false).firstMatch(body);
  if (at == null) return '';
  var rest = body.substring(at.end);
  // the rest of the tag that carried the name, as in Name="X">
  final close = rest.indexOf('>'), open = rest.indexOf('<');
  if (close >= 0 && (open < 0 || close < open)) {
    final tag = rest.substring(0, close);
    if (tag.trimRight().endsWith('/')) return '';
    rest = rest.substring(close + 1);
  }
  // an empty value closes its cell; the next cell is another attribute
  final cells = RegExp(
    r'^(?:\s|:|</(?:th|td|b|strong)>|<(?:td|b|strong)[^>]*>)*',
  ).firstMatch(rest)!;
  rest = rest.substring(cells.end);
  final end = rest.indexOf('<');
  return (end < 0 ? rest.split('\n').first : rest.substring(0, end))
      .replaceAll('&nbsp;', ' ')
      .trim();
}

/// A point inside the border, to ask a map service about: the middle of the
/// widest stretch of a line drawn across it.
GeoPoint? pointInside(List<List<GeoPoint>> rings) {
  if (rings.isEmpty) return null;
  var south = 90.0, north = -90.0;
  for (final p in rings.first) {
    south = min(south, p.lat);
    north = max(north, p.lat);
  }
  GeoPoint? best;
  var width = 0.0;
  for (final share in const [0.5, 0.35, 0.65]) {
    final lat = south + (north - south) * share;
    final crossings = <double>[];
    for (final ring in rings) {
      for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
        final a = ring[i], b = ring[j];
        if ((a.lat > lat) != (b.lat > lat)) {
          crossings.add(
            a.lon + (b.lon - a.lon) * (lat - a.lat) / (b.lat - a.lat),
          );
        }
      }
    }
    crossings.sort();
    for (var i = 0; i + 1 < crossings.length; i += 2) {
      if (crossings[i + 1] - crossings[i] > width) {
        width = crossings[i + 1] - crossings[i];
        best = (lat: lat, lon: (crossings[i] + crossings[i + 1]) / 2);
      }
    }
  }
  return best;
}
