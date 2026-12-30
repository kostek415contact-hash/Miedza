import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/data/uldk.dart';
import 'package:miedza/domain/models.dart';
import 'package:miedza/ui/field_list_place.dart';

void main() {
  testWidgets('borders are fetched with the typed precinct', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory());
    farm.saveParcel(const Parcel(id: 'p', number: '213/1', area: 300));
    final asked = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: FieldListPlacePage(
          farm: farm,
          parcelIds: const {'p'},
          lookup: (id) async {
            asked.add(id);
            return (
              const UldkParcel(
                id: '302807_2.0026.213/1',
                number: '213/1',
                precinct: 'Obręb',
                commune: 'Gmina',
                mapArea: 420,
              ),
              'POLYGON((17 52,17.001 52,17.001 52.001,17 52))',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(asked, isEmpty);
    await tester.enterText(find.byType(TextField), '302807_2.0026');
    await tester.tap(find.text('Pobierz działki'));
    await tester.pumpAndSettle();
    expect(asked, ['302807_2.0026.213/1']);
    expect(farm.parcels.single.outline, startsWith('POLYGON'));
    expect(farm.parcels.single.area, 420);
    expect(find.text('213/1: granica pobrana'), findsOneWidget);
  });
}
