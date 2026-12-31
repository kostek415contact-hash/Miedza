import '../../domain/office/application_gml.dart';
import '../../domain/fields/geo.dart';
import '../../domain/fields/models.dart';
import '../core/farm.dart';
import '../core/store.dart';

/// Draws the crops of the season where the application file says they lie: the
/// same letter on the same parcel. A drawing already there is left alone
/// unless [replace] is set. Returns how many crops were placed.
int placeCrops(
  Farm farm,
  List<DeclaredParcel> declared, {
  bool replace = false,
}) {
  var placed = 0;
  for (final d in declared) {
    final centre = d.centre;
    if (centre == null) continue;
    final matching = [
      for (final c in farm.crops)
        if (c.season == farm.season &&
            c.plotLabel.toUpperCase() == d.label.toUpperCase() &&
            c.parts.any(
              (part) => farm.allParcels.any(
                (p) =>
                    p.id == part.parcelId &&
                    (p.outline.isEmpty ||
                        insideOutline(centre, parseOutline(p.outline))),
              ),
            ))
          c,
    ];
    // a main crop and a catch crop share the ground; two alike are a guess
    for (final kind in CropKind.values) {
      final alike = matching.where((c) => c.kind == kind).toList();
      if (alike.length != 1 || (!replace && alike.single.shape.isNotEmpty)) {
        continue;
      }
      farm.saveCrop(
        Crop.fromJson(alike.single.id, {
          ...alike.single.toJson(),
          'shape': d.outline,
        }),
      );
      placed++;
    }
  }
  return placed;
}

/// Adds the parcel of a border file, or gives the border to the one the farm
/// has already under this identifier or number.
void saveParcelBorder(Farm farm, ParcelBorder b) {
  final old = farm.allParcels
      .where(
        (p) =>
            p.retired == null &&
            (b.cadastralId.isNotEmpty && p.cadastralId.isNotEmpty
                ? p.cadastralId == b.cadastralId
                : p.number == b.number),
      )
      .firstOrNull;
  farm.saveParcel(
    old == null
        ? Parcel(
            id: Store.newId(),
            number: b.number,
            area: b.area,
            cadastralId: b.cadastralId,
            outline: b.outline,
          )
        : Parcel.fromJson(old.id, {
            ...old.toJson(),
            if (b.cadastralId.isNotEmpty) 'cadastral_id': b.cadastralId,
            'outline': b.outline,
            // an area from a list of works only says how much is used
            if (b.area > old.area) 'area': b.area,
          }),
  );
}
