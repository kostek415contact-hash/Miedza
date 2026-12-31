import 'dart:math';

import 'package:pdfrx/pdfrx.dart';

import '../../domain/office/application_gml.dart';
import '../../domain/office/application_info.dart';
import '../../domain/office/application_pdf.dart';
import '../../domain/fields/cut.dart';
import '../../domain/fields/geo.dart';
import '../../domain/fields/models.dart';
import '../core/farm.dart';
import '../maps/uldk.dart';

/// What was read from the PDF of an application.
class PdfApplication {
  const PdfApplication(this.season, this.parcels, [this.info]);

  final ApplicationInfo? info;

  final int season;
  final List<DeclaredParcel> parcels;
}

/// Reads the tables of the application, and fetches the borders of the parcels
/// the farm does not have. The maps are not read: the crops come without
/// drawings, which are downloaded from the agency or made by hand. Throws
/// FormatException for any other PDF.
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
    final asked = <String>{};
    for (final row in application.rows) {
      if (!asked.add(row.number)) continue;
      final own = farm.parcels
          .where(
            (p) => p.cadastralId.isNotEmpty
                ? p.cadastralId == row.parcelId
                : p.number == row.number,
          )
          .firstOrNull;
      if (own != null && own.outline.isNotEmpty) continue;
      var wkt = '';
      try {
        wkt = await outline(row.parcelId) ?? '';
      } catch (_) {
        // no connection: the parcel can be completed later
      }
      if (wkt.isEmpty) continue;
      final used = application.rows
          .where((r) => r.parcelId == row.parcelId)
          .fold(0, (sum, r) => sum + r.area);
      borders[row.number] = ParcelBorder(
        number: row.number,
        cadastralId: row.parcelId,
        area: max(used, overlapArea(parseOutline(wkt))),
        outline: wkt,
      );
    }
    return PdfApplication(application.season, [
      for (final r in application.rows)
        DeclaredParcel(
          label: r.label,
          area: r.area,
          crop: cropName(r.crop),
          parcelNumber: r.number,
          parcelId: r.parcelId,
          border: borders[r.number],
          land: application.land[r.number],
          rings: const [],
          catchCrop: application.catchCrops[r.label] ?? '',
          payments: [
            for (final c in r.codes)
              if (!c.startsWith('E_')) c,
          ],
          ecoSchemes: [
            for (final c in r.codes)
              if (c.startsWith('E_')) c,
          ],
        ),
    ], application.info);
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
