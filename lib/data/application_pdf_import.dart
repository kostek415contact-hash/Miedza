import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:pdfrx/pdfrx.dart';

import '../domain/application_gml.dart';
import '../domain/application_pdf.dart';
import '../domain/cut.dart';
import '../domain/geo.dart';
import '../domain/map_trace.dart';
import '../domain/models.dart';
import 'farm.dart';
import 'uldk.dart';

/// What was read from the PDF of an application.
class PdfApplication {
  const PdfApplication(this.season, this.parcels, this.undrawn);

  final int season;
  final List<DeclaredParcel> parcels;

  /// Letters of the crops which could not be read off the maps.
  final List<String> undrawn;
}

/// The map picture as the system lays it on the page, in PDF points and pixels.
const _pageWidth = 595.28, _left = 10.0, _top = 57.0, _shown = 575.0;
const _width = 900, _height = 1190;

/// Reads the table and the maps of the application, and fetches the borders of
/// the parcels the farm does not have. Throws FormatException for any other
/// PDF. Without a connection the crops come without drawings.
Future<PdfApplication> readApplicationPdfFile(
  String path,
  Farm farm, {
  Future<String?> Function(String id) outline = fetchOutline,
}) async {
  await pdfrxFlutterInitialize();
  final document = await PdfDocument.openFile(path);
  try {
    final application = readApplicationPdf([
      for (final page in document.pages)
        (await page.loadText())?.fullText ?? '',
    ]);
    final borders = <String, ParcelBorder>{};
    final rings = <String, List<List<GeoPoint>>>{};
    for (final row in application.rows) {
      if (rings.containsKey(row.number)) continue;
      final own = farm.parcels
          .where(
            (p) => p.cadastralId.isNotEmpty
                ? p.cadastralId == row.parcelId
                : p.number == row.number,
          )
          .firstOrNull;
      var wkt = own?.outline ?? '';
      if (wkt.isEmpty) {
        try {
          wkt = await outline(row.parcelId) ?? '';
        } catch (_) {
          // no connection: the parcel can be completed later
        }
        if (wkt.isNotEmpty) {
          final used = application.rows
              .where((r) => r.parcelId == row.parcelId)
              .fold(0, (sum, r) => sum + r.area);
          final ground = overlapArea(parseOutline(wkt));
          borders[row.number] = ParcelBorder(
            number: row.number,
            cadastralId: row.parcelId,
            area: max(used, ground),
            outline: wkt,
          );
        }
      }
      rings[row.number] = parseOutline(wkt);
    }
    final drawn = <String, List<GeoPoint>>{};
    for (final sheet in application.sheets) {
      final border = rings[sheet.number] ?? const [];
      if (border.isEmpty || sheet.page >= document.pages.length) continue;
      final page = document.pages[sheet.page];
      const scale = _width / _shown;
      final image = await page.render(
        x: (_left * scale).round(),
        y: (_top * scale).round(),
        width: _width,
        height: _height,
        fullWidth: _pageWidth * scale,
        fullHeight: _pageWidth * scale * page.height / page.width,
      );
      if (image == null) continue;
      final pixels = Uint8List.fromList(image.pixels);
      image.dispose();
      drawn.addAll(
        await compute(_read, (
          pixels,
          {
            for (final r in application.rows)
              if (sheet.labels.contains(r.label) && r.number == sheet.number)
                r.label: r.area,
          },
          border,
          drawn.values.toList(),
        )),
      );
    }
    return PdfApplication(
      application.season,
      [
        for (final r in application.rows)
          DeclaredParcel(
            label: r.label,
            area: r.area,
            crop: cropName(r.crop),
            parcelNumber: r.number,
            parcelId: r.parcelId,
            border: borders[r.number],
            rings: [?drawn[r.label]],
            payments: [
              for (final c in r.codes)
                if (!c.startsWith('E_')) c,
            ],
            ecoSchemes: [
              for (final c in r.codes)
                if (c.startsWith('E_')) c,
            ],
          ),
      ],
      [
        for (final r in application.rows)
          if (!drawn.containsKey(r.label)) r.label,
      ],
    );
  } finally {
    await document.dispose();
  }
}

/// Square metres of a border, in ares.
Ares overlapArea(List<List<GeoPoint>> rings) {
  if (rings.isEmpty) return 0;
  final all = rings.expand((r) => r);
  final lats = all.map((p) => p.lat), lons = all.map((p) => p.lon);
  final box = [
    (lat: lats.reduce(min), lon: lons.reduce(min)),
    (lat: lats.reduce(min), lon: lons.reduce(max)),
    (lat: lats.reduce(max), lon: lons.reduce(max)),
    (lat: lats.reduce(max), lon: lons.reduce(min)),
  ];
  return (overlap(box, rings) / 100).round();
}

/// The likeliest reading of one map which fits the parcel and does not lie on
/// a crop already placed.
Map<String, List<GeoPoint>> _read(
  (Uint8List, Map<String, int>, List<List<GeoPoint>>, List<List<GeoPoint>>)
  work,
) {
  final (pixels, areas, border, taken) = work;
  final sheet = traceSheet(pixels, _width, _height);
  for (final fields in matchFields(sheet, areas).take(4)) {
    final placed = placeFields(sheet, fields, areas, border);
    if (placed != null && !placed.values.any((r) => _lies(r, taken))) {
      return placed;
    }
  }
  return const {};
}

/// Whether most of [ring] is inside one of [others].
bool _lies(List<GeoPoint> ring, List<List<GeoPoint>> others) {
  for (final other in others) {
    final middle = (
      lat: ring.fold(0.0, (s, p) => s + p.lat) / ring.length,
      lon: ring.fold(0.0, (s, p) => s + p.lon) / ring.length,
    );
    if (insideOutline(middle, [other])) return true;
  }
  return false;
}
