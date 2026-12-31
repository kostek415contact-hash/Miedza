import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/system/crdt.dart';
import 'package:miedza/ui/settings/changes_page.dart';

ChangeSet _change(String cid, String device, String name, List<String> base) =>
    ChangeSet(
      cid: cid,
      kind: 'machine',
      rid: 'm1',
      hlc: Hlc.format(1700000000000 + cid.length, 0, device),
      device: device,
      ops: {'name': Op(name, base: base)},
    );

void main() {
  testWidgets('a field changed twice is shown and can be restored', (
    tester,
  ) async {
    final farm = Farm(Store.memory());
    farm.store.receive([
      _change('a', 'one', 'Older', const []),
      _change('bb', 'two', 'Newer', const []),
    ], onServer: true);
    await tester.pumpWidget(MaterialApp(home: ChangesPage(farm: farm)));
    expect(find.text('Do sprawdzenia: 1'), findsOneWidget);
    await tester.tap(find.text('Przywróć'));
    await tester.pumpAndSettle();
    expect(farm.store.conflicts(), isEmpty);
    expect(farm.store.record('machine', 'm1')!.data['name'], 'Older');
    farm.store.close();
  });
}
