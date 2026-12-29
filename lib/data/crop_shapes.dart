import '../domain/geo.dart';
import '../domain/models.dart';
import '../domain/shapes.dart';
import 'farm.dart';
import 'store.dart';

/// Splitting and merging drawn crops, as on the map of eWniosekPlus.
extension CropShapes on Farm {
  /// The drawn outline of a crop. A crop filling its parcels whole has their
  /// outlines; null when nobody knows where on a parcel the crop lies.
  Rings? geometryOf(Crop crop) {
    if (crop.shape.isNotEmpty) return parseOutline(crop.shape);
    final out = <List<GeoPoint>>[];
    for (final part in crop.parts) {
      final parcel = allParcels.where((p) => p.id == part.parcelId).firstOrNull;
      if (parcel == null || parcel.outline.isEmpty || part.area < parcel.area) {
        return null;
      }
      out.addAll(parseOutline(parcel.outline));
    }
    return out.isEmpty ? null : out;
  }

  /// Both pieces keep the plant. The first keeps the identity of the crop.
  (Crop, Crop) splitDrawn(Crop crop, Rings first, Rings second, String label) {
    final a = <CropPart>[], b = <CropPart>[];
    for (final part in crop.parts) {
      final parcel = allParcels.firstWhere((p) => p.id == part.parcelId);
      final ground = parseOutline(parcel.outline);
      final one = areaOf(first, ground), two = areaOf(second, ground);
      // the areas on record are shared out, so that nothing gets lost
      final share = one + two == 0
          ? part.area
          : (part.area * one / (one + two)).round();
      if (share > 0) a.add(CropPart(part.parcelId, share));
      if (part.area > share) {
        b.add(CropPart(part.parcelId, part.area - share));
      }
    }
    final kept = Crop.fromJson(crop.id, {
      ...crop.toJson(),
      'parts': [for (final p in a) p.toJson()],
      'shape': wktOf(first),
    });
    final made = Crop.fromJson(Store.newId(), {
      ...crop.toJson(),
      'parts': [for (final p in b) p.toJson()],
      'shape': wktOf(second),
      'plot_label': label,
      // sprays and fertilisers from before the split reached this ground too
      'origin': [...crop.origin, crop.id],
    });
    saveCrop(kept);
    saveCrop(made);
    return (kept, made);
  }

  /// [other] becomes part of [crop], under the plant named. The records of
  /// both stay with the result.
  Crop mergeDrawn(Crop crop, Crop other, String name, String eppo) {
    final areas = <String, int>{};
    for (final p in [...crop.parts, ...other.parts]) {
      areas[p.parcelId] = (areas[p.parcelId] ?? 0) + p.area;
    }
    final sown = [crop.sownOn, other.sownOn].nonNulls.toList()..sort();
    final made = Crop.fromJson(crop.id, {
      ...crop.toJson(),
      'name': name,
      'eppo': eppo,
      'variety': crop.variety == other.variety ? crop.variety : '',
      'sown_on': sown.firstOrNull?.toIso8601String().substring(0, 10),
      'parts': [
        for (final e in areas.entries) CropPart(e.key, e.value).toJson(),
      ],
      'shape': wktOf([...geometryOf(crop)!, ...geometryOf(other)!]),
      'origin': {...crop.origin, ...other.origin, other.id}.toList(),
    });
    saveCrop(made);
    removeMerged(other);
    return made;
  }
}
