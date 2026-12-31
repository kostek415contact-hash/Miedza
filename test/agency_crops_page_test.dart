import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/fields/declared_crops.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/ui/fields/agency_crops_page.dart';

void main() {
  test('adds a declared crop once and then only corrects it', () {
    final farm = Farm(Store.memory(), clock: () => DateTime(2026, 12, 30));
    const own = OwnCrop(
      AgencyCrop(
        id: 'a',
        plant: 'pszenica zwyczajna ozima',
        area: 100,
        rings: [
          [
            (lat: 52.0, lon: 17.0),
            (lat: 52.0, lon: 17.001),
            (lat: 52.001, lon: 17.001),
          ],
        ],
      ),
      [CropPart('p', 100)],
    );
    saveAgencyCrops(farm, [own], 2026);
    saveAgencyCrops(farm, [own], 2026);
    final crop = farm.crops.single;
    expect(crop.season, 2026);
    expect(crop.eppo, 'TRZAW');
    expect(crop.shape, startsWith('MULTIPOLYGON'));
    expect(crop.areaOn('p'), 100);
  });
}
