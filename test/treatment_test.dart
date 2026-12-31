import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/records/export.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/records/treatment.dart';

Treatment treatment(DateTime date, {List<int?> days = const [null]}) =>
    Treatment(
      id: Store.newId(),
      cropId: 'c',
      date: date,
      area: 420,
      products: [
        for (final d in days)
          UsedProduct(name: '=A;"B"', dose: '1,5', preHarvestDays: d),
      ],
      cropName: 'pszenica',
      parcels: '123/4',
    );

void main() {
  test('the longest pre-harvest interval counts', () {
    final a = treatment(DateTime(2027, 3, 20), days: [14, 35, null]);
    expect(a.harvestFrom, DateTime(2027, 4, 24)); // across a clock change
    expect(treatment(DateTime(2027, 5, 1)).harvestFrom, isNull);
    expect(
      harvestAllowedFrom([
        a,
        treatment(DateTime(2027, 6, 1), days: [1]),
      ]),
      DateTime(2027, 6, 2),
    );
  });

  test('the export takes the date range and escapes cells', () {
    final all = [
      for (final d in [1, 2, 3]) treatment(DateTime(2027, 4, d)),
    ];
    expect(inRange(all, DateTime(2027, 4, 2), DateTime(2027, 4, 3)).length, 2);
    final csv = treatmentsCsv([all.first], ['Data']);
    expect(csv, startsWith('\uFEFFData\r\n2027-04-01;'));
    expect(csv, contains('"\'=A;""B"""'));
  });

  test('a sprayed crop stays; a backup restores the records', () {
    final dir = Directory.systemTemp.createTempSync('miedza_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final farm = Farm(Store.open('${dir.path}/a.db'));
    const crop = Crop(
      id: 'c',
      name: 'pszenica',
      season: 2027,
      parts: [CropPart('p', 420)],
    );
    farm.saveCrop(crop);
    farm.saveTreatment(treatment(DateTime(2027, 4, 1)));
    expect(farm.canDeleteCrop(crop), isFalse);

    final copy = File('${dir.path}/copy.db')
      ..writeAsBytesSync(farm.store.snapshot());
    farm.deleteTreatment(farm.treatments.single.id);
    farm.restore(copy.path);
    expect(farm.treatments.single.parcels, '123/4');
    expect(File('${dir.path}/before-restore.db').existsSync(), isTrue);

    final other = File('${dir.path}/x.txt')..writeAsStringSync('nothing');
    expect(() => farm.restore(other.path), throwsFormatException);
    expect(farm.treatments, hasLength(1));
  });
}
