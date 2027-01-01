import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../domain/fields/crop_catalog.dart';
import '../../domain/office/field_list.dart';
import '../../domain/records/field_work.dart';
import '../../domain/fields/models.dart';
import '../../domain/office/schemes.dart';
import '../../domain/records/treatment.dart';
import '../../l10n/strings.dart';
import '../core/farm.dart';
import '../registers/register_asset.dart';

/// The same row always gets the same identifier, so a list imported again
/// adds only what is new.
String _id(List<Object> of) =>
    sha1.convert(utf8.encode(of.join('|'))).toString().substring(0, 16);

WorkKind _workKind(ListRow r) {
  if (r.kind == ListKind.sowing) return WorkKind.sowing;
  if (r.kind == ListKind.harvest) return WorkKind.harvest;
  final a = r.action.toLowerCase();
  if (a.contains('orka')) return WorkKind.ploughing;
  if (a.contains('włókow') || a.contains('bronow')) return WorkKind.harrowing;
  if (a.startsWith('wał')) return WorkKind.rolling;
  if (RegExp('talerz|podoryw|agregat|uprawa').hasMatch(a)) {
    return WorkKind.cultivation;
  }
  return WorkKind.other;
}

const _schemeCodes = {'E_MPW': EcoScheme.catchCrop, 'E_WSG': EcoScheme.straw};

/// Parcels of the list which the farm does not have yet.
List<String> newParcels(Farm farm, List<ListRow> rows) => {
  for (final r in rows)
    if (_parcelFor(farm, r) == null) r.number,
}.toList();

Parcel? _parcelFor(Farm farm, ListRow r) => farm.allParcels
    .where(
      (p) =>
          p.retired == null &&
          (p.number == r.number || p.cadastralId == r.parcel),
    )
    .firstOrNull;

/// The crop of the farm a group of rows is about, so that no second one is
/// made over it. [alone]: the list names this crop once on the parcel, so the
/// letter may differ.
Crop? _same(List<Crop> there, ListRow r, {required bool alone}) {
  final name = r.crop.toLowerCase();
  final named = there.where((c) => c.name.toLowerCase() == name).toList();
  final lettered = named.where(
    (c) => c.plotLabel.toUpperCase() == r.label.toUpperCase(),
  );
  if (lettered.isNotEmpty) return lettered.first;
  final unlettered = named.where((c) => c.plotLabel.isEmpty);
  if (unlettered.isNotEmpty) return unlettered.first;
  if (alone && named.length == 1) return named.single;
  // "pszenica" and "pszenica ozima" under the same letter
  if (r.label.isEmpty) return null;
  return there.where((c) {
    final other = c.name.toLowerCase();
    return c.plotLabel.toUpperCase() == r.label.toUpperCase() &&
        (other.startsWith('$name ') || name.startsWith('$other '));
  }).firstOrNull;
}

/// Saves the list; returns how many entries were not there before.
int saveFieldList(Farm farm, List<ListRow> rows) {
  // parcels first: as large as the most their agricultural parcels need
  for (final number in newParcels(farm, rows)) {
    final mine = rows.where((r) => r.number == number).toList();
    final parts = <int, Map<String, int>>{};
    for (final r in mine) {
      (parts[r.season] ??= {})['${r.label}|${r.catchCrop}'] = r.ares;
    }
    var area = 0;
    for (final season in parts.values) {
      var main = 0;
      for (final e in season.entries) {
        if (e.key.endsWith('false')) main += e.value;
      }
      final all = main == 0 ? season.values.first : main;
      if (all > area) area = all;
    }
    farm.saveParcel(
      Parcel(
        id: _id(['parcel', mine.first.parcel]),
        number: number,
        area: area,
        cadastralId: mine.first.parcel == number ? '' : mine.first.parcel,
      ),
    );
  }

  final ordered = [...rows]..sort((a, b) => a.date.compareTo(b.date));
  final crops = <String, List<ListRow>>{};
  for (final r in ordered) {
    (crops['${_parcelFor(farm, r)!.id}|${r.season}|${r.label}|${r.crop}'] ??=
            [])
        .add(r);
  }
  // what is there already is left alone, with any corrections made to it
  final known = {
    for (final kind in ['work', 'treatment', 'fertilisation'])
      ...farm.store.all(kind).keys,
  };
  var added = 0;
  for (final group in crops.values) {
    final first = group.first;
    final parcel = _parcelFor(farm, first)!;
    final kind = first.catchCrop ? CropKind.catchCrop : CropKind.main;
    final sown = group.where((r) => r.kind == ListKind.sowing).firstOrNull;
    final harvest = group.where((r) => r.kind == ListKind.harvest).firstOrNull;
    final twins = crops.values
        .where(
          (g) =>
              g.first.season == first.season &&
              g.first.crop.toLowerCase() == first.crop.toLowerCase() &&
              g.first.catchCrop == first.catchCrop &&
              _parcelFor(farm, g.first)!.id == parcel.id,
        )
        .length;
    final before = _same(
      [
        for (final c in farm.crops)
          if (c.season == first.season &&
              c.kind == kind &&
              c.areaOn(parcel.id) > 0)
            c,
      ],
      first,
      alone: twins == 1,
    );
    final key = cropCatalog.keys
        .where((k) => t(k).toLowerCase() == first.crop.toLowerCase())
        .firstOrNull;
    final ares = first.ares > parcel.area ? parcel.area : first.ares;
    final crop =
        before ??
        Crop(
          id: _id([
            'crop',
            first.parcel,
            first.season,
            first.label,
            first.crop,
          ]),
          name: first.crop,
          season: first.season,
          kind: kind,
          plotLabel: first.label,
          eppo: cropCatalog[key] ?? '',
          parts: [CropPart(parcel.id, ares)],
        );
    farm.saveCrop(
      Crop.fromJson(crop.id, {
        ...crop.toJson(),
        if (crop.sownOn == null && sown != null)
          'sown_on': sown.date.toIso8601String().substring(0, 10),
        if (crop.endedOn == null && harvest != null) ...{
          'ended_on': harvest.date.toIso8601String().substring(0, 10),
          'end_kind': EndKind.harvest.name,
        },
      }),
    );

    for (final r in group) {
      final id = _id([
        'row',
        r.parcel,
        r.season,
        r.label,
        r.date.toIso8601String(),
        r.kind.name,
        r.action,
        r.product,
      ]);
      if (!known.add(id)) continue;
      added++;
      switch (r.kind) {
        case ListKind.spray:
          farm.saveTreatment(
            Treatment(
              id: id,
              cropId: crop.id,
              date: r.date,
              area: r.ares,
              cropName: crop.name,
              parcels: parcel.number,
              plotLabel: r.label,
              eppo: crop.eppo,
              reason: r.note.split('przyczyna:').last.trim(),
              products: [
                UsedProduct(
                  name: r.product,
                  permitNo: register.byName(r.product)?.permitNo ?? '',
                  dose: r.dose,
                  unit: r.unit,
                ),
              ],
            ),
          );
        case ListKind.fertilisation:
          farm.saveFertilisation(
            Fertilisation(
              id: id,
              cropId: crop.id,
              date: r.date,
              area: r.ares,
              cropArea: r.ares,
              cropName: crop.name,
              parcels: parcel.number,
              plotLabel: r.label,
              name: r.product,
              type: FertiliserType.values.firstWhere(
                (f) => f.unit == r.unit,
                orElse: () => FertiliserType.mineral,
              ),
              dose: r.dose,
              // the nitrogen of a mineral fertiliser stands in its name
              content:
                  RegExp(r'(\d+(?:,\d+)?)\s*%').firstMatch(r.product)?[1] ?? '',
            ),
          );
        case ListKind.work || ListKind.sowing || ListKind.harvest:
          farm.saveWork(
            Work(
              id: id,
              cropId: crop.id,
              kind: _workKind(r),
              date: r.date,
              done: true,
              note: [r.action, r.note].where((s) => s.isNotEmpty).join('. '),
            ),
          );
      }
    }

    final schemes = {for (final r in group) ?_schemeCodes[r.scheme]};
    if (schemes.isNotEmpty) {
      final declared = farm.declarations
          .where((d) => d.season == first.season && d.parcelId == parcel.id)
          .firstOrNull;
      farm.saveDeclaration(
        Declaration(
          season: first.season,
          parcelId: parcel.id,
          schemes: {...?declared?.schemes, ...schemes},
        ),
      );
    }
  }
  return added;
}
