import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/fields/cut.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/ui/fields/cut_page.dart';

/// Two squares of 200 m side by side.
Parcel _square(String id, double east) {
  const centre = (lat: 52.8, lon: 17.2);
  final flat = Flat(centre);
  final corners = [
    for (final (x, y) in const [(0, 0), (200, 0), (200, 200), (0, 200), (0, 0)])
      flat.toGeo(east + x, y.toDouble()),
  ];
  return Parcel(
    id: id,
    number: id,
    area: 400,
    outline: 'POLYGON((${corners.map((p) => '${p.lon} ${p.lat}').join(',')}))',
  );
}

void main() {
  final a = _square('a', 0), b = _square('b', 200);
  final flat = Flat((lat: 52.8, lon: 17.2));

  test('a rectangle in the middle of a parcel', () {
    final parts = cutParts(rectangle(flat.toGeo(100, 100), 100, 50), [a, b]);
    expect(parts.single.parcelId, 'a');
    expect(parts.single.area, 50);
  });

  test('a turned rectangle on the edge of two parcels', () {
    final parts = cutParts(rectangle(flat.toGeo(200, 100), 100, 100, 30), [
      a,
      b,
    ]);
    expect(parts.map((p) => p.area), [50, 50]);
  });

  test('the crop already there gives up the land', () {
    const wheat = Crop(
      id: 'w',
      name: 'Pszenica ozima',
      season: 2027,
      parts: [CropPart('a', 400)],
    );
    const cut = Crop(
      id: 'c',
      name: 'Kukurydza',
      season: 2027,
      parts: [CropPart('a', 50)],
      shape: 'POLYGON((17 52,17.1 52,17.1 52.1,17 52))',
    );
    expect(makeRoom(cut, [a], [wheat]).single.areaOn('a'), 350);
    expect(Crop.fromJson('c', cut.toJson()).shape, cut.shape);
  });

  testWidgets('a typed rectangle becomes a crop', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 2, 1));
    farm.saveParcel(a);
    await tester.pumpWidget(
      MaterialApp(
        home: CutPage(farm: farm, parcel: a),
      ),
    );
    await tester.enterText(find.byKey(const ValueKey('cut.width')), '100');
    await tester.enterText(find.byKey(const ValueKey('cut.length')), '100');
    await tester.enterText(find.byType(TextFormField).last, 'Groch');
    await tester.pumpAndSettle();
    final add = find.widgetWithText(
      FilledButton,
      'Dodaj uprawę na tym kawałku',
    );
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Dodaj'));
    await tester.pumpAndSettle();
    expect(farm.crops.single.area, 100);
    expect(farm.crops.single.shape, startsWith('POLYGON'));
    expect(tester.takeException(), isNull);
  });
}
