import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/maps/crop_shapes.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/fields/geo.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/fields/shapes.dart';

void main() {
  // about 137 m by 111 m
  const ground =
      'POLYGON((17.0 52.0,17.002 52.0,17.002 52.001,17.0 52.001,17.0 52.0))';

  Farm make() {
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 4, 12));
    farm.saveParcel(
      const Parcel(id: 'p', number: '1', area: 153, outline: ground),
    );
    farm.saveCrop(
      const Crop(
        id: 'w',
        name: 'pszenica',
        season: 2027,
        parts: [CropPart('p', 153)],
      ),
    );
    return farm;
  }

  Crop potato(String shape) => Crop(
    id: 'z',
    name: 'ziemniak',
    season: 2027,
    parts: const [CropPart('p', 30)],
    shape: shape,
  );

  for (final (name, shape) in [
    (
      'a strip inside',
      'POLYGON((17.0008 52.0002,17.0012 52.0002,17.0012 52.0008,17.0008 52.0008,17.0008 52.0002))',
    ),
    (
      'a strip touching a side',
      'POLYGON((17.0008 52.0002,17.0012 52.0002,17.0012 52.001,17.0008 52.001,17.0008 52.0002))',
    ),
    (
      'a strip sticking out',
      'POLYGON((17.0008 52.0002,17.0012 52.0002,17.0012 52.0012,17.0008 52.0012,17.0008 52.0002))',
    ),
  ]) {
    test('$name is taken from the crop below, once', () {
      final farm = make();
      final z = potato(shape);
      final drawn = parseOutline(shape);
      final wheat = farm.crops.single;
      final (found, m) = farm.covered(z, drawn).single;
      final left = farm.giveUp(found, drawn)!;
      final ground = parseOutline(farm.parcels.single.outline);
      expect(areaOf(parseOutline(left.shape)), closeTo(areaOf(ground) - m, 30));
      expect(left.area, lessThan(wheat.area));
      farm.saveCrop(left);
      farm.saveCrop(z);
      expect(farm.covered(z, drawn), isEmpty);
    });
  }

  test('a field drawn around a strip goes round it, cut to the parcel', () {
    final farm = make();
    farm.deleteCrop(farm.crops.single);
    const strip =
        'POLYGON((17.0008 52.0002,17.0012 52.0002,17.0012 52.0008,17.0008 52.0008,17.0008 52.0002))';
    farm.saveCrop(potato(strip));
    final (fit, round) = farm.fitted(
      const Crop(
        id: 'w',
        name: 'pszenica',
        season: 2027,
        parts: [CropPart('p', 1)],
      ),
      // wider than the parcel on every side
      parseOutline(
        'POLYGON((16.999 51.999,17.003 51.999,17.003 52.002,16.999 52.002,16.999 51.999))',
      ),
    );
    expect(round.single.$1.name, 'ziemniak');
    final parcel = areaOf(parseOutline(farm.parcels.single.outline));
    expect(areaOf(fit), closeTo(parcel - areaOf(parseOutline(strip)), 30));
  });

  test('nothing is left of a crop covered whole', () {
    final farm = make();
    final drawn = parseOutline(ground);
    expect(farm.giveUp(farm.crops.single, drawn), isNull);
  });
}
