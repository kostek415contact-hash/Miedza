/// A made-up farm for trying the app out. Every record has an id which starts
/// with `sample-`, so that all of it can be removed at once.
library;

import '../../domain/animals/animals.dart';
import '../../domain/records/field_work.dart';
import '../../domain/animals/herd.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';
import 'farm.dart';

const samplePrefix = 'sample-';

extension Sample on Farm {
  bool get hasSample => allParcels.any((p) => p.id.startsWith(samplePrefix));

  bool get mayLoadSample => isOwner && allParcels.isEmpty && animals.isEmpty;

  void loadSample() {
    saveParcel(const Parcel(id: '${samplePrefix}p1', number: '101', area: 480));
    saveParcel(const Parcel(id: '${samplePrefix}p2', number: '102', area: 220));
    for (final (id, crop, parcel, area) in [
      ('c1', 'crops.winter_wheat', 'p1', 480),
      ('c2', 'crops.potato', 'p2', 220),
    ]) {
      saveCrop(
        Crop(
          id: '$samplePrefix$id',
          name: t(crop),
          season: season,
          parts: [CropPart('$samplePrefix$parcel', area)],
        ),
      );
    }
    saveWork(
      Work(
        id: '${samplePrefix}w1',
        cropId: '${samplePrefix}c1',
        kind: WorkKind.ploughing,
        date: today,
        done: true,
      ),
    );
    saveBuilding(
      Building(
        id: '${samplePrefix}b1',
        name: t('sample.barn'),
        species: Species.cattle,
        rows: 1,
        perRow: 4,
      ),
    );
    for (final (i, name) in ['Malina', 'Krasula'].indexed) {
      saveAnimal(
        Animal(
          id: '${samplePrefix}a$i',
          kind: HerdKind.cow,
          name: name,
          tag: 'PL00000000000$i',
          building: '${samplePrefix}b1',
          place: 's0-$i',
        ),
      );
    }
  }

  void removeSample() => removeStartingWith(samplePrefix);
}
