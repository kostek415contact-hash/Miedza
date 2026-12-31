import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/l10n/strings.dart';
import 'package:miedza/ui/records/machines_page.dart';

void main() {
  testWidgets('a repair is offered from the list and added again', (
    tester,
  ) async {
    final farm = Farm(Store.memory());
    await tester.pumpWidget(MaterialApp(home: MachineForm(farm: farm)));
    final field = find.widgetWithText(TextFormField, t('machine.entry'));
    await tester.enterText(field, 'oleju');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, t('suggest.repair.1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(t('machine.add_entry')));
    await tester.pumpAndSettle();
    expect(find.text(t('suggest.repair.1')), findsOneWidget);
  });
}
