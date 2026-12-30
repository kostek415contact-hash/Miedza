import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:pdfrx/pdfrx.dart';

import '../domain/application_gml.dart';
import '../domain/application_info.dart';
import '../domain/application_pdf.dart';
import '../domain/cut.dart';
import '../domain/geo.dart';
import '../domain/map_trace.dart';
import '../domain/models.dart';
import 'farm.dart';
import '../domain/map_hatch.dart';
import 'uldk.dart';

/// What was read from the PDF of an application.
class PdfApplication {
  const PdfApplication(this.season, this.parcels, this.undrawn, [this.info]);

  final ApplicationInfo? info;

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
    final excluded = <String, List<List<GeoPoint>>>{};
    const scale = _width / _shown;
    for (final MapEntry(key: number, value: border) in rings.entries) {
      if (border.isEmpty) continue;
      final areas = {
        for (final r in application.rows)
          if (r.number == number) r.label: r.area,
      };
      // every map of the parcel is tried, as each shows some crops best
      final reads = <(Map<String, List<GeoPoint>>, double)>[];
      // the hatching is taken from the map that was laid best
      var closest = double.infinity;
      for (final sheet in application.sheets) {
        if (sheet.number != number || sheet.page >= document.pages.length) {
          continue;
        }
        final page = document.pages[sheet.page];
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
        final read = await compute(_read, (
          pixels,
          areas,
          sheet.labels.toSet(),
          border,
        ));
        if (read == null) continue;
        final (rings, cost, ground) = read;
        reads.add((rings, cost));
        if (cost < closest) {
          closest = cost;
          excluded[number] = ground;
        }
      }
      final fitted = fitToDeclared(
        bestOfMaps(reads, areas, border),
        areas,
        border,
      );
      drawn.addAll(fromNeighbours(fitted, areas, border));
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
            land: application.land[r.number],
            catchCrop: application.catchCrops[r.label] ?? '',
            excluded: outlineText(excluded[r.number] ?? const []),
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
      application.info,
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

(Map<String, List<GeoPoint>>, double, List<List<GeoPoint>>)? _read(
  (Uint8List, Map<String, int>, Set<String>, List<List<GeoPoint>>) work,
) {
  final (pixels, areas, centred, border) = work;
  SheetFit? laid;
  final read = readSheet(
    pixels,
    _width,
    _height,
    areas,
    centred,
    border,
    placed: (fit) => laid = fit,
  );
  if (read == null) return null;
  return (
    read.$1,
    read.$2,
    excludedGround(pixels, _width, _height, laid!, border),
  );
}
