import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/domain/application_gml.dart';
import 'package:miedza/ui/application_import.dart';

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
}
