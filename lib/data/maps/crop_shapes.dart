import '../../domain/fields/cut.dart';
import '../../domain/fields/geo.dart';
import '../../domain/fields/models.dart';
import '../../domain/fields/shapes.dart';
import '../core/farm.dart';
import '../core/store.dart';

/// The ground of [p] the agency counts as arable; all of it while unknown.
Rings farmable(Parcel p) =>
    parseOutline(p.eligible.isEmpty ? p.outline : p.eligible);

/// The ground of [p] which the agency does not count as arable.
/// Worked out once for every pair of outlines: maps ask on every frame.
Rings barrenOf(Parcel p) => p.eligible.isEmpty || p.outline.isEmpty
    ? const []
    : _barren[(p.outline, p.eligible)] ??= without(
        parseOutline(p.outline),
        parseOutline(p.eligible),
      );

final _barren = <(String, String), Rings>{};
final _remaining = <(String, String), Rings>{};

/// Splitting and merging drawn crops, as on the map of eWniosekPlus.
extension CropShapes on Farm {
  /// The drawn outline of a crop. A crop filling its parcels whole has their
  /// outlines without what other crops are drawn on, so that an entry added
  /// later (say from a list) never hides a drawing; null when nobody knows
  /// where on a parcel the crop lies.
  Rings? geometryOf(Crop crop) {
    if (crop.shape.isNotEmpty) return parseOutline(crop.shape);
    final out = <List<GeoPoint>>[];
    for (final part in crop.parts) {
      final parcel = allParcels.where((p) => p.id == part.parcelId).firstOrNull;
      if (parcel == null ||
          parcel.outline.isEmpty ||
          part.area < parcel.usable) {
        return null;
      }
      out.addAll(_left(parcel, crop));
    }
    return out.isEmpty ? null : out;
  }

  /// The ground of [parcel] not drawn as another crop of the same season.
  Rings _left(Parcel parcel, Crop crop) {
    final ground = farmable(parcel);
    final taken = [
      for (final c in crops)
        if (c.id != crop.id &&
            c.season == crop.season &&
            c.kind == crop.kind &&
            !c.ended &&
            c.shape.isNotEmpty &&
            c.areaOn(parcel.id) > 0)
          c.shape,
    ];
    if (taken.isEmpty) return ground;
    final key = (
      parcel.eligible.isEmpty ? parcel.outline : parcel.eligible,
      taken.join(';'),
    );
    return _remaining[key] ??= () {
      var left = ground;
      for (final shape in taken) {
        left = without(left, parseOutline(shape));
      }
      return areaOf(left) < 100 ? const <List<GeoPoint>>[] : left;
    }();
  }

  /// The crops growing at the same time on ground which [shape] of [crop]
  /// covers: each with what it covers in square metres.
  /// [among] replaces the saved crops, for a plan which is not saved yet.
  List<(Crop, double)> covered(
    Crop crop,
    Rings shape, [
    Iterable<Crop>? among,
  ]) => [
    for (final c in among ?? crops)
      if (c.id != crop.id &&
          c.season == crop.season &&
          c.kind == crop.kind &&
          !c.ended)
        if (geometryOf(c) case final other?)
          if (areaOf(shape, other) case final m when m >= 100) (c, m),
  ];

  /// A drawing of [crop] as it is to be kept: cut to the borders of the
  /// parcels, and around the smaller crops it takes in. The smaller of two
  /// crops keeps its ground, so a field drawn around a strip goes round it.
  (Rings, List<(Crop, double)>) fitted(
    Crop crop,
    Rings drawn, [
    Iterable<Crop>? among,
  ]) {
    var shape = onGround(drawn, [
      for (final p in parcels)
        if (p.outline.isNotEmpty) parseOutline(p.outline),
    ]);
    // what the agency does not count as arable is never sown
    for (final p in parcels) {
      shape = without(shape, barrenOf(p));
    }
    final round = <(Crop, double)>[];
    for (final (other, m) in covered(crop, shape, among)) {
      final ground = geometryOf(other)!;
      if (areaOf(ground) < areaOf(shape)) {
        shape = without(shape, ground);
        round.add((other, m));
      }
    }
    return (shape, round);
  }

  /// The area of every parcel which a fitted [shape] takes. All the arable
  /// ground of a parcel gives exactly its figure.
  List<CropPart> partsOf(Rings shape) {
    final out = <CropPart>[];
    for (final p in parcels) {
      if (p.outline.isEmpty || shape.isEmpty) continue;
      final here = areaOf(shape, parseOutline(p.outline));
      var ares = (here / 100).round();
      if (p.eligible.isEmpty) {
        if (ares > p.area) ares = p.area;
      } else if (areaOf(farmable(p)) - here < 100 || ares > p.usable) {
        ares = p.usable;
      }
      if (ares >= minPiece) out.add(CropPart(p.id, ares));
    }
    return out;
  }

  /// What [old] looks like after giving up [shape]; null when nothing of it
  /// would be left.
  Crop? giveUp(Crop old, Rings shape) {
    final rest = without(geometryOf(old)!, shape);
    final parts = <CropPart>[];
    for (final part in old.parts) {
      final parcel = allParcels.where((p) => p.id == part.parcelId).firstOrNull;
      if (parcel == null || parcel.outline.isEmpty) {
        parts.add(part);
        continue;
      }
      // never more than on record, so taking away twice changes nothing
      final left = (areaOf(rest, parseOutline(parcel.outline)) / 100).round();
      final ares = left < part.area ? left : part.area;
      if (ares >= minPiece) parts.add(CropPart(part.parcelId, ares));
    }
    if (rest.isEmpty || parts.isEmpty) return null;
    return Crop.fromJson(old.id, {
      ...old.toJson(),
      'parts': [for (final p in parts) p.toJson()],
      'shape': wktOf(rest),
    });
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
