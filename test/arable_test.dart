import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/maps/crop_shapes.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/fields/cut.dart';
import 'package:miedza/domain/fields/geo.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/fields/shapes.dart';
import 'package:miedza/ui/rotation/rotation_page.dart';
import 'package:miedza/ui/fields/zoom_map.dart';

final flat = Flat((lat: 52.8, lon: 17.2));
List<GeoPoint> box(double east, double north) => [
  for (final (x, y) in [(0.0, 0.0), (east, 0.0), (east, north), (0.0, north)])
    flat.toGeo(x, y),
];

// 4 ha, of which the eastern half hectare is not arable
Parcel parcel() => Parcel(
  id: 'p',
  number: '12',
  area: 400,
  arable: 350,
  outline: wktOf([box(200, 200)]),
  eligible: outlineText([box(175, 200)]),
);

void main() {
  test('the ground the agency does not count stays out of a crop', () {
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 3, 20));
    farm.saveParcel(parcel());
    const crop = Crop(id: '', name: 'owies', season: 2027, parts: []);
    // drawn over the whole parcel
    final (fit, _) = farm.fitted(crop, [box(200, 200)]);
    expect(areaOf(fit), closeTo(35000, 100));
    expect(farm.partsOf(fit).single.area, 350);
    // drawn over the barren strip only
    final strip = [
      for (final (x, y) in [(180.0, 0.0), (200.0, 0.0), (200.0, 99.0)])
        flat.toGeo(x, y),
    ];
    expect(farm.partsOf(farm.fitted(crop, [strip]).$1), isEmpty);
    // a crop on all the arable ground is drawn without the strip
    farm.saveCrop(
      const Crop(
        id: 'c',
        name: 'owies',
        season: 2027,
        parts: [CropPart('p', 350)],
      ),
    );
    expect(areaOf(farm.geometryOf(farm.crops.single)!), closeTo(35000, 100));
  });

  testWidgets('a crop of the rotation may be marked over the whole parcel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 3, 20));
    farm.saveParcel(parcel());
    farm.saveCrop(
      const Crop(
        id: 'c',
        name: 'owies',
        season: 2027,
        parts: [CropPart('p', 100)],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ParcelPlanPage(farm: farm, parcel: 'p', season: 2027),
      ),
    );
    Future<void> tap(String label) async {
      await tester.ensureVisible(find.text(label).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
    }

    await tap('Zaznacz uprawę');
    expect(find.textContaining('Szare to grunt nieuprawiany'), findsOneWidget);
    await tap('Cała działka');
    // the saved crop of this row is being marked anew, not added to it
    expect(find.textContaining('Uprawy zajmują'), findsNothing);
    await tap('Użyj zaznaczenia');
    expect(tester.takeException(), isNull);
    expect(find.byType(ZoomMap), findsOneWidget);
    expect(find.widgetWithText(TextField, '3,50'), findsOneWidget);
  });
}
