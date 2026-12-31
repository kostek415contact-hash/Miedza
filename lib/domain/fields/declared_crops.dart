/// The crops declared to the payment agency, as its public map service gives
/// them: without names or numbers, so the farmer's own are those which lie on
/// the farmer's parcels.
library;

import 'dart:convert';
import 'dart:math';

import '../office/application_gml.dart';
import 'crop_catalog.dart';
import 'cut.dart';
import 'geo.dart';
import 'models.dart';
import 'shapes.dart';

/// The smallest share of a declared crop which has to lie on the farm's
/// parcels for it to be the farm's own.
const ownShare = 0.8;

/// One crop as the service gives it.
class AgencyCrop {
  const AgencyCrop({
    required this.id,
    required this.plant,
    required this.area,
    required this.rings,
  });

  final String id;

  /// The plant as the agency writes it.
  final String plant;
  final Ares area;
  final List<List<GeoPoint>> rings;
}

/// A crop lying on the farm, with the ares it takes of each parcel.
class OwnCrop {
  const OwnCrop(this.crop, this.parts);

  final AgencyCrop crop;
  final List<CropPart> parts;
}

/// Reads GeoJSON in EPSG:2180. Throws FormatException for any other answer.
List<AgencyCrop> readAgencyCrops(String body) {
  final Object? json = jsonDecode(body);
  if (json case {'features': final List<Object?> features}) {
    return [
      for (final feature in features)
        if (feature case {
          'id': final String id,
          'geometry': {'type': final String type, 'coordinates': final List c},
          'properties': final Map<String, Object?> p,
        })
          if (_rings(type, c) case final rings when rings.isNotEmpty)
            AgencyCrop(
              id: id,
              plant: '${p['roslina'] ?? ''}'.trim(),
              area: _ares('${p['pow'] ?? ''}'),
              rings: rings,
            ),
    ];
  }
  throw const FormatException('not a feature collection');
}

/// "5.84 ha" as ares.
Ares _ares(String text) {
  final ha = double.tryParse(text.split(' ').first.replaceAll(',', '.'));
  return ha == null ? 0 : (ha * 100).round();
}

/// Every ring of a Polygon or MultiPolygon; holes are rings too.
List<List<GeoPoint>> _rings(String type, List<Object?> coordinates) {
  final polygons = type == 'MultiPolygon' ? coordinates : [coordinates];
  return [
    for (final polygon in polygons)
      for (final ring in polygon! as List)
        if ((ring as List).length >= 4)
          [
            // the last point repeats the first
            for (final xy in ring.take(ring.length - 1))
              fromPuwg92(
                ((xy as List)[0] as num).toDouble(),
                (xy[1] as num).toDouble(),
              ),
          ],
  ];
}

/// Which of [crops] lie on [parcels] in [ownShare] or more. A neighbour's crop
/// only touches the border and stays out.
List<OwnCrop> ownCrops(List<AgencyCrop> crops, List<Parcel> parcels) {
  final outlines = {
    for (final p in parcels)
      if (parseOutline(p.outline) case final rings when rings.isNotEmpty)
        p: rings,
  };
  return [
    for (final crop in crops)
      if (_partsOf(crop, outlines) case final parts when parts.isNotEmpty)
        OwnCrop(crop, parts),
  ];
}

/// Measured on a grid of points laid over the crop: simple, and good to a
/// fraction of an are whatever the shape.
List<CropPart> _partsOf(
  AgencyCrop crop,
  Map<Parcel, List<List<GeoPoint>>> outlines,
) {
  final flat = Flat(crop.rings.first.first);
  final xy = [
    for (final ring in crop.rings)
      for (final p in ring) flat.toMetres(p),
  ];
  final west = xy.map((p) => p.$1).reduce(min);
  final east = xy.map((p) => p.$1).reduce(max);
  final south = xy.map((p) => p.$2).reduce(min);
  final north = xy.map((p) => p.$2).reduce(max);
  final step = max(0.5, sqrt((east - west) * (north - south)) / 120);
  var all = 0;
  final on = <Parcel, int>{};
  for (var x = west + step / 2; x < east; x += step) {
    for (var y = south + step / 2; y < north; y += step) {
      final point = flat.toGeo(x, y);
      if (!insideOutline(point, crop.rings)) continue;
      all++;
      for (final e in outlines.entries) {
        if (insideOutline(point, e.value)) {
          on[e.key] = (on[e.key] ?? 0) + 1;
          break;
        }
      }
    }
  }
  final own = on.values.fold(0, (a, b) => a + b);
  if (all == 0 || own / all < ownShare) return const [];
  return [
    for (final e in on.entries)
      if (min((crop.area * e.value / own).round(), e.key.area) case final ares
          when ares > 0)
        CropPart(e.key.id, ares),
  ];
}

/// The name to keep for a plant of the agency: the one of the catalog where it
/// is the same plant, so that "pszenica zwyczajna ozima" is "Pszenica ozima".
String agencyCropName(String plant) {
  final name = plant.replaceAll('zwyczajna ', '').replaceAll('zwyczajny ', '');
  return name.isEmpty ? '' : name[0].toUpperCase() + name.substring(1);
}

/// The catalog entry of a name, given the translated names of the catalog;
/// "Kukurydza na kiszonkę" belongs to "Kukurydza".
String? catalogKey(String name, String Function(String key) translate) {
  final lower = name.toLowerCase();
  return cropCatalog.keys
          .where((k) => translate(k).toLowerCase() == lower)
          .firstOrNull ??
      cropCatalog.keys
          .where((k) => lower.startsWith('${translate(k).toLowerCase()} '))
          .firstOrNull;
}

/// The crop without a plot letter, as one downloaded from the agency, which a
/// plot of the application is: a main crop of the same plant on the parcel,
/// the closest in area.
Crop? unlettered(
  List<Crop> crops, {
  required int season,
  required String parcelId,
  required Ares area,
  required String name,
  required String Function(String key) translate,
}) {
  final key = catalogKey(name, translate);
  final found = [
    for (final c in crops)
      if (c.season == season &&
          c.kind == CropKind.main &&
          c.plotLabel.isEmpty &&
          c.areaOn(parcelId) > 0 &&
          (c.name.toLowerCase() == name.toLowerCase() ||
              (key != null && catalogKey(c.name, translate) == key)))
        c,
  ];
  int off(Crop c) => (c.areaOn(parcelId) - area).abs();
  found.sort((a, b) => off(a).compareTo(off(b)));
  return found.firstOrNull;
}

/// How far a corner of a declared crop is pulled to the border of a parcel, in
/// metres: the agency's borders and those of the land register differ a little.
const agencyReach = 2.5;

/// The reach for declared crops, which are often drawn askew to the border.
const agencyDrawingReach = 4.5;

/// [rings] with the corners near a border of [parcels] moved onto it. A shape
/// whose size a long reach would change much, as a narrow strip along a border,
/// is pulled from [agencyReach] only.
Rings onBorders(
  Rings rings,
  List<Parcel> parcels, {
  double reach = agencyReach,
}) {
  final borders = [
    for (final p in parcels)
      if (parseOutline(p.outline) case final r when r.isNotEmpty) r,
  ];
  Rings pulled(double from) => [
    for (final ring in rings)
      [for (final p in ring) snapToBorders(p, borders, from) ?? p],
  ];
  final found = pulled(reach);
  if (reach <= agencyReach) return found;
  final before = areaOf(rings);
  return (areaOf(found) - before).abs() > before * 0.05
      ? pulled(agencyReach)
      : found;
}

/// Reads the reference areas: by feature, the cadastral id and square metres.
/// Throws FormatException for any other answer.
Map<String, (String, double, Rings)> readEligible(String body) {
  final Object? json = jsonDecode(body);
  if (json case {'features': final List<Object?> features}) {
    return {
      for (final feature in features)
        if (feature case {
          'id': final String id,
          'geometry': {'type': final String type, 'coordinates': final List c},
          'properties': {
            'id_dz_ref': final String parcel,
            'pow': final Object pow,
          },
        })
          if (double.tryParse('$pow'.split(' ').first) case final area?)
            id: (parcel, area, _rings(type, c)),
    };
  }
  throw const FormatException('not a feature collection');
}
