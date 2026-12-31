import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/records/field_work.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/ui/records/field_log.dart';
import 'package:miedza/ui/records/records_page.dart';

void main() {
  testWidgets('works of all fields in one list with filters', (tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 9, 12));
    for (final (id, number, crop) in [
      ('a', '1', 'żyto'),
      ('b', '2', 'owies'),
    ]) {
      farm.saveParcel(Parcel(id: id, number: number, area: 500));
      farm.saveCrop(
        Crop(id: crop, name: crop, season: 2027, parts: [CropPart(id, 500)]),
      );
    }
    farm.saveWork(
      Work(
        id: '1',
        cropId: 'żyto',
        kind: WorkKind.ploughing,
        date: DateTime(2027, 8, 1),
        done: true,
      ),
    );
    farm.saveWork(
      Work(
        id: '2',
        cropId: 'owies',
        kind: WorkKind.harrowing,
        date: DateTime(2027, 9, 1),
        done: true,
      ),
    );
    expect(fieldLog(farm).map((e) => e.crop.name), ['owies', 'żyto']);
    expect(fieldLog(farm, parcelId: 'a').single.crop.name, 'żyto');
    expect(fieldLog(farm, cropName: 'owies').single.parcels, '2');
    expect(fieldLog(farm, from: DateTime(2027, 8, 15)), hasLength(1));
    expect(fieldLogSection(fieldLog(farm)).rows.first[4], 'Orka');

    await tester.pumpWidget(MaterialApp(home: RecordsPage(farm: farm)));
    await tester.tap(find.text('Prace'));
    await tester.pumpAndSettle();
    expect(find.text('Prace polowe'), findsOneWidget);
    expect(find.textContaining('Bronowanie'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
