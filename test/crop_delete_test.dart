import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/ui/records/work_pages.dart';

void main() {
  testWidgets('deleting a crop leads back from its card', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 4, 12));
    farm.saveParcel(const Parcel(id: 'p', number: '1', area: 100));
    farm.saveCrop(
      const Crop(
        id: 'c',
        name: 'rzepak',
        season: 2027,
        parts: [CropPart('p', 100)],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => WorkPage(farm: farm, cropId: 'c'),
              ),
            ),
            child: const Text('list'),
          ),
        ),
      ),
    );
    Future<void> tap(Finder what) async {
      await tester.ensureVisible(what.last);
      await tester.tap(what.last);
      await tester.pumpAndSettle();
    }

    await tap(find.text('list'));
    await tap(find.byIcon(Icons.edit_outlined));
    await tap(find.text('Usuń'));
    await tap(find.text('Usuń'));
    expect(farm.crops, isEmpty);
    expect(find.text('list'), findsOneWidget);
    expect(find.byType(WorkPage), findsNothing);
  });
}
