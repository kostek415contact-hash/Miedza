import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/fields/models.dart';

void main() {
  late Farm farm;
  setUp(() {
    farm = Farm(Store.memory(), clock: () => DateTime(2027, 4, 12, 15));
    farm.saveParcel(const Parcel(id: 'p', number: '123/4', area: 800));
  });

  const wheat = Crop(
    id: 'c',
    name: 'pszenica',
    season: 2027,
    parts: [CropPart('p', 420)],
  );

  test('a parcel with crops cannot be deleted', () {
    farm.saveCrop(wheat);
    farm.deleteParcel('p');
    expect(farm.parcels, hasLength(1));
  });

  test('a finished crop stays in the records', () {
    final ended = wheat.finish(farm.today, EndKind.harvest);
    farm.saveCrop(ended);
    farm.deleteCrop(ended);
    expect(farm.crops, hasLength(1));
  });

  test('an unfinished crop can be deleted, then the parcel too', () {
    farm.saveCrop(wheat);
    farm.deleteCrop(wheat);
    expect(farm.crops, isEmpty);
    farm.deleteParcel('p');
    expect(farm.parcels, isEmpty);
  });

  test('settings are restored from the store', () {
    farm.setSeason(2028);
    farm.setTheme('night');
    final again = Farm(farm.store);
    expect(again.season, 2028);
    expect(again.theme, 'night');
  });
}
