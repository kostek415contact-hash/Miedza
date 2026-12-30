import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/domain/application_gml.dart';
import 'package:miedza/domain/application_info.dart';
import 'package:miedza/domain/models.dart';
import 'package:miedza/ui/application_import.dart';
import 'package:miedza/ui/zoom_map.dart';

void main() {
  testWidgets('a PDF import shows the map and saves the drawings', (
    tester,
  ) async {
    final farm = Farm(Store.memory());
    const outline =
        'MULTIPOLYGON(((17.0 52.0,17.002 52.0,17.002 52.002,17.0 52.002,17.0 52.0)))';
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => ApplicationImportPage(
              farm: farm,
              declared: const [
                DeclaredParcel(
                  label: 'A',
                  area: 100,
                  crop: 'Pszenica ozima',
                  parcelNumber: '15',
                  parcelId: '123456_2.0001.15',
                  border: ParcelBorder(
                    number: '15',
                    cadastralId: '123456_2.0001.15',
                    area: 300,
                    outline: outline,
                  ),
                  rings: [
                    [
                      (lat: 52.0, lon: 17.0),
                      (lat: 52.0, lon: 17.001),
                      (lat: 52.001, lon: 17.001),
                    ],
                  ],
                ),
              ],
              undrawn: const ['D'],
            ),
          ),
        );
    await tester.pumpAndSettle();
    expect(find.textContaining('D'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Zapisz'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Zapisz'));
    await tester.pumpAndSettle();
    expect(farm.parcels.single.outline, outline);
    expect(farm.crops.single.shape, isNotEmpty);
  });

  testWidgets('a drawing corrected by hand and the data of the application', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory())..setSeason(2026);
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => ApplicationImportPage(
              farm: farm,
              declared: const [
                DeclaredParcel(
                  label: 'C',
                  area: 100,
                  crop: 'Pszenżyto ozime',
                  parcelNumber: '15',
                  parcelId: '123456_2.0001.15',
                  catchCrop: 'facelia, gorczyca',
                  ecoSchemes: ['E_MPW'],
                  land: DeclaredLand(
                    area: 320,
                    province: 'mazowieckie',
                    county: 'płocki',
                    commune: 'Bielsk',
                    precinct: 'PRZYKŁADOWO',
                  ),
                  border: ParcelBorder(
                    number: '15',
                    cadastralId: '123456_2.0001.15',
                    area: 300,
                    outline: 'MULTIPOLYGON(((17.0 52.0,17.002 52.0,17.002 52.002,17.0 52.002,17.0 52.0)))',
                  ),
                  rings: [],
                ),
              ],
              info: const ApplicationInfo(
                season: 2026,
                document: '111222333-PLA-26-0002',
                payments: [(name: 'ONW', ares: 100)],
              ),
            ),
          ),
        );
    await tester.pumpAndSettle();
    expect(find.text('111222333-PLA-26-0002'), findsOneWidget);

    // the crop had no drawing: it is made by tapping three corners
    await tester.scrollUntilVisible(
      find.text('Narysuj obrys'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Narysuj obrys'));
    await tester.pumpAndSettle();
    final map = tester.getCenter(find.byType(ZoomMap));
    for (final at in const [Offset(-80, -80), Offset(80, -60), Offset(0, 90)]) {
      await tester.tapAt(map + at);
      await tester.pump(const Duration(milliseconds: 400));
    }
    await tester.tap(find.text('Gotowe'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Zapisz'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Zapisz'));
    await tester.pumpAndSettle();
    final parcel = farm.parcels.single;
    expect(parcel.area, 320);
    expect(parcel.commune, 'Bielsk');
    expect(parcel.province, 'mazowieckie');
    final main = farm.crops.singleWhere((c) => c.kind == CropKind.main);
    final catches = farm.crops.singleWhere((c) => c.kind == CropKind.catchCrop);
    expect(main.shape, isNotEmpty);
    expect(catches.name, 'facelia, gorczyca');
    expect(catches.shape, main.shape);
    expect(farm.applicationOf(2026)!.payments.single.name, 'ONW');
  });
}
