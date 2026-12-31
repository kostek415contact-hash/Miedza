import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/maps/parcel_split.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/office/schemes.dart';
import 'package:miedza/ui/fields/parcel_split_pages.dart';

Farm _farm() {
  final farm = Farm(Store.memory(), clock: () => DateTime(2027, 2, 1));
  farm.saveParcel(const Parcel(id: 'a', number: '12', area: 900));
  farm.saveParcel(const Parcel(id: 'b', number: '13', area: 300));
  for (final (id, season, parcel, area) in [
    ('old', 2026, 'a', 900),
    ('new', 2027, 'a', 900),
    ('next', 2027, 'b', 300),
  ]) {
    farm.saveCrop(
      Crop(
        id: id,
        name: 'Owies',
        season: season,
        parts: [CropPart(parcel, area)],
      ),
    );
  }
  return farm;
}

Crop _crop(Farm farm, String id) => farm.crops.firstWhere((c) => c.id == id);

void main() {
  test('a split keeps the past and shares the crops', () {
    final farm = _farm();
    farm.saveDeclaration(
      const Declaration(
        season: 2027,
        parcelId: 'a',
        schemes: {EcoScheme.catchCrop},
      ),
    );
    final made = farm.splitParcel(farm.parcels.first, [
      (number: '12/A', area: 600),
      (number: '12/B', area: 300),
    ], 2027);
    expect(farm.parcels.map((p) => p.number), ['12/A', '12/B', '13']);
    expect(farm.allParcels.length, 4);
    expect(_crop(farm, 'old').parts.single.parcelId, 'a');
    expect([for (final p in _crop(farm, 'new').parts) p.area], [600, 300]);
    expect(farm.lineage(made.last.id), {made.last.id, 'a'});
    expect(farm.declarations.map((d) => d.parcelId).toSet(), {
      made[0].id,
      made[1].id,
    });
  });

  test('a merge adds up crops and areas', () {
    final farm = _farm();
    final made = farm.mergeParcels(farm.parcels, '12', 2027);
    expect((made.area, farm.parcels.single.id), (1200, made.id));
    expect(_crop(farm, 'new').areaOn(made.id), 900);
    expect(_crop(farm, 'next').areaOn(made.id), 300);
    expect(_crop(farm, 'old').areaOn('a'), 900);
    expect(farm.lineage(made.id), {made.id, 'a', 'b'});
  });

  testWidgets('a parcel is split on its screen', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = _farm();
    await tester.pumpWidget(
      MaterialApp(
        home: SplitParcelPage(farm: farm, parcel: farm.parcels.first),
      ),
    );
    await tester.enterText(find.byKey(const ValueKey('area0')), '5');
    await tester.pump();
    await tester.tap(find.text('Dopisz resztę do ostatniej'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Podziel'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Podziel'));
    await tester.pumpAndSettle();
    expect(farm.parcels.map((p) => p.area), [500, 400, 300]);
    expect(tester.takeException(), isNull);
  });
}
