import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/domain/field_work.dart';
import 'package:miedza/domain/models.dart';
import 'package:miedza/ui/app.dart';
import 'package:miedza/ui/farm_icons.dart';

Farm _farm() {
  final farm = Farm(Store.memory(), clock: () => DateTime(2027, 4, 12));
  farm.saveParcel(const Parcel(id: 'p', number: '87', area: 610));
  farm.saveCrop(
    const Crop(
      id: 'c',
      name: 'rzepak',
      season: 2027,
      parts: [CropPart('p', 610)],
    ),
  );
  return farm;
}

void main() {
  testWidgets('a field work goes from the start to the journal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = _farm();
    await tester.pumpWidget(MiedzaApp(farm: farm));

    Future<void> tap(Finder what) async {
      await tester.ensureVisible(what.last);
      await tester.tap(what.last);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Inny wpis'));
    expect(find.text('Co robiłeś?'), findsOneWidget);
    await tap(find.text('Wałowanie'));
    await tap(find.text('Zapisz'));
    expect(farm.worksOf('c').single.kind, WorkKind.rolling);
    await tap(find.text('Gotowe'));

    await tap(find.text('Więcej'));
    await tap(find.text('Pola i płodozmian'));
    await tap(find.text('Dziennik'));
    expect(find.text('Wałowanie · rzepak'), findsOneWidget);
    await tap(find.text('Opryski'));
    expect(find.text('Nie ma jeszcze wpisów.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every place opens on a narrow and a wide screen', (
    tester,
  ) async {
    for (final size in const [Size(360, 740), Size(1280, 800)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final farm = _farm()..setTheme('copper');
      await tester.pumpWidget(MiedzaApp(key: UniqueKey(), farm: farm));
      await tester.pumpAndSettle();
      final places = size.width < 800
          ? [
              'Obora',
              'Wróć',
              'Magazyn',
              'Wróć',
              'Więcej',
              'Pola i płodozmian',
              'Dziennik',
              'Wróć',
            ]
          : [
              'Pola',
              'Obora',
              'Magazyn',
              'Pieniądze',
              'Terminy',
              'Ustawienia',
              'Start',
            ];
      for (final place in places) {
        await tester.ensureVisible(find.text(place).last);
        await tester.tap(find.text(place).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$place $size');
      }
    }
  });

  test('icon paths stay inside the grid', () {
    final bounds = svgPath('M12 3c4 5 6 8 6 11c0 8-12 8-12 0z').getBounds();
    expect((bounds.left, bounds.top), (6, 3));
    expect(bounds.right, 18);
  });
}
