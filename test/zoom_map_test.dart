import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/fields/cut.dart';
import 'package:miedza/domain/fields/geo.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/fields/shapes.dart';
import 'package:miedza/ui/fields/crop_form.dart';
import 'package:miedza/ui/fields/zoom_map.dart';

final flat = Flat((lat: 52.8, lon: 17.2));
final field = [
  for (final (x, y) in [(0.0, 0.0), (200.0, 0.0), (200.0, 200.0), (0.0, 200.0)])
    flat.toGeo(x, y),
];

void main() {
  testWidgets('pinch and buttons zoom, one finger moves', (tester) async {
    late MapView view;
    var drags = 0, cancelled = 0;
    var claim = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ZoomMap(
          fit: field,
          ortho: false,
          onDragStart: (_, _) => claim,
          onDrag: (_, _) => drags++,
          onDragCancel: () => cancelled++,
          overlay: (v) {
            view = v;
            return const SizedBox.expand();
          },
        ),
      ),
    );
    final whole = view.north - view.south;
    final centre = tester.getCenter(find.byType(ZoomMap));
    // two fingers apart
    final a = await tester.startGesture(
      centre - const Offset(40, 0),
      pointer: 1,
    );
    final b = await tester.startGesture(
      centre + const Offset(40, 0),
      pointer: 2,
    );
    for (var i = 0; i < 5; i++) {
      await a.moveBy(const Offset(-20, 0));
      await b.moveBy(const Offset(20, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(view.north - view.south, lessThan(whole / 1.8));
    final zoomed = view.centre;
    await tester.timedDrag(
      find.byType(ZoomMap),
      const Offset(0, 100),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    expect(view.centre.lat, greaterThan(zoomed.lat));
    await tester.tap(find.byTooltip('Pokaż całość'));
    await tester.pump();
    expect(view.north - view.south, closeTo(whole, 1e-9));
    await tester.tap(find.byTooltip('Przybliż'));
    await tester.pump();
    expect(view.north - view.south, closeTo(whole / 1.6, 1e-9));
    // the wheel
    await tester.sendEventToBinding(
      PointerScrollEvent(position: centre, scrollDelta: const Offset(0, -50)),
    );
    await tester.pump();
    expect(view.north - view.south, lessThan(whole / 1.9));
    // a claimed finger draws and leaves the map in place
    claim = true;
    final still = view.centre;
    await tester.drag(find.byType(ZoomMap), const Offset(100, 100));
    expect(drags, greaterThan(0));
    expect(view.centre, still);
    expect(cancelled, 0);
  });

  testWidgets('a new crop is marked on the map', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2026, 3, 20));
    farm.saveParcel(
      Parcel(id: 'p', number: '12', area: 400, outline: wktOf([field])),
    );
    await tester.pumpWidget(MaterialApp(home: CropForm(farm: farm)));
    await tester.enterText(find.byType(TextField).first, 'Owies');
    await tester.ensureVisible(find.text('Zaznacz na mapie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zaznacz na mapie'));
    await tester.pumpAndSettle();
    final box = tester.getRect(find.byType(ZoomMap));
    for (final d in const [
      Offset(-60, -60),
      Offset(60, -60),
      Offset(60, 60),
      Offset(-60, 60),
    ]) {
      await tester.tapAt(box.center + d);
      await tester.pump();
    }
    await tester.ensureVisible(find.text('Użyj zaznaczenia'));
    await tester.tap(find.text('Użyj zaznaczenia'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Zapisz'));
    await tester.tap(find.widgetWithText(FilledButton, 'Zapisz'));
    await tester.pumpAndSettle();
    final crop = farm.crops.single;
    expect(crop.shape, isNotEmpty);
    expect(crop.area, inExclusiveRange(20, 400));
    expect(tester.takeException(), isNull);
  });
}
