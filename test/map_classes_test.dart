import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/maps/class_shapes.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/fields/class_map.dart';
import 'package:miedza/domain/fields/geo.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/ui/fields/map_page.dart';
import 'package:miedza/ui/fields/zoom_map.dart';

void main() {
  const outline = 'POLYGON((17 52,17.003 52,17.003 52.002,17 52.002,17 52))';

  testWidgets('the classes are fetched once, shown and can be changed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory());
    farm.saveParcel(
      Parcel(
        id: 'p',
        number: '15',
        area: 300,
        outline: outline,
        soil: 'RIVa,RV',
      ),
    );
    var asked = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MapPage(
          farm: farm,
          classes: (p) async {
            asked++;
            return classMapText([
              ClassShape('', p.area, parseOutline(outline)),
            ]);
          },
        ),
      ),
    );
    await tester.tap(find.text('Klasy gleb'));
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(find.text('? 3,00 ha'), findsOneWidget);

    await tester.tapAt(tester.getCenter(find.byType(ZoomMap)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RV'));
    await tester.pumpAndSettle();
    expect(readClassMap(farm.parcels.single.classMap).single.name, 'RV');
    expect(find.text('RV 3,00 ha'), findsOneWidget);
    expect(asked, 1);
  });

  test('the picture asked for keeps the scale of the written names', () {
    final ask = classPicture(parseOutline(outline));
    expect((ask.box.east - ask.box.west) / ask.width, closeTo(5.72e-6, 2e-8));
    expect(
      (ask.box.north - ask.box.south) / ask.height,
      closeTo(5.72e-6, 2e-8),
    );
    final uri = classPictureUri(ask.box, ask.width, ask.height);
    expect(uri.queryParameters['LAYERS'], 'kontury');
  });
}
