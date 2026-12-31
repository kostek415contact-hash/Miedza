/// Splitting and merging parcels. The old parcel is kept, marked as retired,
/// so that records of earlier seasons still point at it. Crops and
/// declarations from the chosen season on move to the new parcels.
library;

import '../../domain/fields/geo.dart';
import '../../domain/fields/land_class.dart';
import '../../domain/fields/models.dart';
import '../../domain/office/schemes.dart';
import '../core/farm.dart';
import '../core/store.dart';

typedef NewParcel = ({String number, Ares area});

extension ParcelChanges on Farm {
  /// The parcel and everything it was made of.
  Set<String> lineage(String id) {
    final byId = {for (final p in allParcels) p.id: p};
    final out = <String>{};
    void add(String x) {
      if (!out.add(x)) return;
      for (final o in byId[x]?.origin ?? const <String>[]) {
        add(o);
      }
    }

    add(id);
    return out;
  }

  /// [parts] must add up to the area of [old].
  List<Parcel> splitParcel(Parcel old, List<NewParcel> parts, int season) {
    assert(parts.fold(0, (s, p) => s + p.area) == old.area);
    final made = [
      for (final part in parts)
        Parcel(
          id: Store.newId(),
          number: part.number,
          area: part.area,
          precinct: old.precinct,
          commune: old.commune,
          water: old.water,
          slope: old.slope,
          soil: old.soil,
          origin: [old.id],
        ),
    ];
    _replace([old], made, season, (area, _) {
      var left = area;
      return [
        for (final (i, p) in made.indexed)
          () {
            final share = i == made.length - 1
                ? left
                : (area * p.area / old.area).round().clamp(0, left);
            left -= share;
            return CropPart(p.id, share);
          }(),
      ];
    });
    return made;
  }

  Parcel mergeParcels(List<Parcel> old, String number, int season) {
    final largest = old.reduce((a, b) => b.area > a.area ? b : a);
    final made = Parcel(
      id: Store.newId(),
      number: number,
      area: old.fold(0, (s, p) => s + p.area),
      precinct: largest.precinct,
      commune: largest.commune,
      // the strictest water and slope of the parts
      water: old
          .map((p) => p.water)
          .reduce((a, b) => b.index > a.index ? b : a),
      slope: old.any((p) => p.slope),
      soil: joinSoil(old.map((p) => p.soil)),
      outline: old.every((p) => p.outline.isNotEmpty)
          ? old.map((p) => p.outline).join(' ')
          : '',
      excluded: outlineText([for (final p in old) ...parseOutline(p.excluded)]),
      origin: [for (final p in old) p.id],
    );
    _replace(old, [made], season, (area, _) => [CropPart(made.id, area)]);
    return made;
  }

  void _replace(
    List<Parcel> old,
    List<Parcel> made,
    int season,
    List<CropPart> Function(Ares area, String from) move,
  ) {
    final ids = {for (final p in old) p.id};
    for (final p in made) {
      saveParcel(p);
    }
    for (final crop in crops) {
      if (crop.season < season ||
          !crop.parts.any((p) => ids.contains(p.parcelId))) {
        continue;
      }
      final areas = <String, int>{};
      for (final part in crop.parts) {
        final moved = ids.contains(part.parcelId)
            ? move(part.area, part.parcelId)
            : [part];
        for (final m in moved) {
          areas[m.parcelId] = (areas[m.parcelId] ?? 0) + m.area;
        }
      }
      saveCrop(
        Crop.fromJson(crop.id, {
          ...crop.toJson(),
          'parts': [
            for (final e in areas.entries)
              if (e.value > 0) CropPart(e.key, e.value).toJson(),
          ],
        }),
      );
    }
    final schemes = <int, Set<EcoScheme>>{};
    for (final d in declarations) {
      if (d.season >= season && ids.contains(d.parcelId)) {
        (schemes[d.season] ??= {}).addAll(d.schemes);
        deleteDeclaration(d);
      }
    }
    for (final e in schemes.entries) {
      for (final p in made) {
        saveDeclaration(
          Declaration(season: e.key, parcelId: p.id, schemes: e.value),
        );
      }
    }
    // rules of the rotation of the largest old parcel go on
    final largest = old.reduce((a, b) => b.area > a.area ? b : a);
    final rule = rotationRule('parcel:${largest.id}');
    if (rule.isNotEmpty) {
      for (final p in made) {
        setRotationRule('parcel:${p.id}', rule);
      }
    }
    for (final p in old) {
      saveParcel(Parcel.fromJson(p.id, {...p.toJson(), 'retired': season}));
    }
  }
}
