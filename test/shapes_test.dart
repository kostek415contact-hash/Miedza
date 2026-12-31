import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/maps/crop_shapes.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/fields/cut.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/fields/shapes.dart';
import 'package:miedza/ui/fields/shape_page.dart';
import 'package:miedza/ui/fields/zoom_map.dart';

final flat = Flat((lat: 52.8, lon: 17.2));

Rings square(double east, [double side = 200]) => [
  [
    for (final (x, y) in [(0.0, 0.0), (side, 0.0), (side, side), (0.0, side)])
      flat.toGeo(east + x, y),
  ],
];

Parcel parcel(String id, double east) =>
    Parcel(id: id, number: id, area: 400, outline: wktOf(square(east)));

void main() {
  test('a bent line cuts a field, nothing is lost', () {
    final pieces = splitShape(square(0), [
      flat.toGeo(100, -20),
      flat.toGeo(60, 100),
      flat.toGeo(100, 220),
    ])!;
    final a = areaOf(pieces.$1), b = areaOf(pieces.$2);
    expect(a + b, closeTo(40000, 100));
    expect(a, lessThan(b));
    // a line ending inside does not cut
    expect(
      splitShape(square(0), [flat.toGeo(100, -20), flat.toGeo(100, 100)]),
      isNull,
    );
  });

  test('only shapes with a common border touch', () {
    expect(touching(square(0), square(200)), isTrue);
    expect(touching(square(0), square(230)), isFalse);
  });

  test('split, then merge again, with the sprays following', () {
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 2, 1));
    farm.saveParcel(parcel('a', 0));
    farm.saveParcel(parcel('b', 200));
    const crop = Crop(
      id: 'w',
      name: 'Pszenica ozima',
      season: 2027,
      plotLabel: 'A',
      parts: [CropPart('a', 400), CropPart('b', 400)],
    );
    farm.saveCrop(crop);
    // across both parcels, along the middle
    final pieces = splitShape(farm.geometryOf(crop)!, [
      flat.toGeo(-20, 100),
      flat.toGeo(420, 100),
    ])!;
    final (one, two) = farm.splitDrawn(crop, pieces.$1, pieces.$2, 'B');
    expect([one.area, two.area], [400, 400]);
    expect(two.areaOn('a'), 200);
    expect(farm.idsOf(two.id), {two.id, 'w'});
    expect(touching(farm.geometryOf(one)!, farm.geometryOf(two)!), isTrue);
    final both = farm.mergeDrawn(one, two, 'Kukurydza', 'ZEAMX');
    expect(farm.crops.single.name, 'Kukurydza');
    expect(both.area, 800);
    expect(both.origin, contains(two.id));
    expect(areaOf(farm.geometryOf(both)!), closeTo(80000, 200));
  });

  testWidgets('a line tapped on the map splits the crop', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 2, 1));
    farm.saveParcel(parcel('a', 0));
    farm.saveCrop(
      const Crop(
        id: 'w',
        name: 'Groch',
        season: 2027,
        parts: [CropPart('a', 400)],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CropShapePage(farm: farm, cropId: 'w'),
      ),
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Linia'));
    await tester.pumpAndSettle();
    final map = tester.getRect(find.byType(ZoomMap));
    await tester.tapAt(Offset(map.center.dx, map.top + 3));
    await tester.tapAt(Offset(map.center.dx, map.bottom - 3));
    await tester.pumpAndSettle();
    final end = find.widgetWithText(FilledButton, 'Zakończ podział');
    await tester.ensureVisible(end);
    await tester.pumpAndSettle();
    await tester.tap(end);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Zakończ podział'));
    await tester.pumpAndSettle();
    expect(farm.crops.map((c) => c.area), [200, 200]);
    expect(tester.takeException(), isNull);
  });
}
