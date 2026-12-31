import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/domain/models.dart';
import 'package:miedza/ui/rotation_page.dart';
import 'package:miedza/ui/zoom_map.dart';

void main() {
  testWidgets('wishes are laid out, the way in marked and the plan saved', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory())..setSeason(2026);
    farm.saveParcel(
      const Parcel(
        id: 'p',
        number: '15',
        area: 400,
        outline: 'POLYGON((17 52,17.001 52,17.001 52.001,17 52.001,17 52))',
      ),
    );
    farm.saveCrop(
      Crop(
        id: 'c',
        name: 'Żyto ozime',
        season: 2026,
        parts: const [CropPart('p', 400)],
      ),
    );
    await tester.pumpWidget(MaterialApp(home: FieldPlannerPage(farm: farm)));

    // the edge in the south is the way in
    await tester.tap(find.text('Zaznacz dojazdy'));
    await tester.pump();
    final map = tester.getRect(find.byType(ZoomMap));
    for (var y = map.bottom - 2; farm.parcels.single.access.isEmpty; y -= 8) {
      await tester.tapAt(Offset(map.center.dx, y));
      await tester.pump(const Duration(milliseconds: 400));
    }

    // the rotation fills in the hectares
    await tester.scrollUntilVisible(
      find.text('Uzupełnij z płodozmianu'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Uzupełnij z płodozmianu'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // the rye of last season is what is wished for to begin with
    final list = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.text('Rozłóż na działkach'),
      200,
      scrollable: list,
    );
    await tester.tap(find.text('Rozłóż na działkach'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Zapisz jako uprawy sezonu 2027'),
      200,
      scrollable: list,
    );
    await tester.tap(find.text('Zapisz jako uprawy sezonu 2027'));
    await tester.pumpAndSettle();
    final made = farm.crops.singleWhere((c) => c.season == 2027);
    expect(made.area, 400);
    expect(made.shape, isNotEmpty);
  });

  testWidgets('two crops are set on one parcel', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory())..setSeason(2027);
    farm.saveParcel(const Parcel(id: 'p', number: '15', area: 400));
    farm.saveCrop(
      Crop(
        id: 'c',
        name: 'Żyto ozime',
        season: 2026,
        parts: const [CropPart('p', 400)],
      ),
    );
    await tester.pumpWidget(MaterialApp(home: RotationPage(farm: farm)));
    await tester.scrollUntilVisible(
      find.text('Kilka roślin na tej działce…'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Kilka roślin na tej działce…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.textContaining(' + '), findsOneWidget);
  });
}
