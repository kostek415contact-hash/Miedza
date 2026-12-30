import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/ui/integrations_page.dart';

void main() {
  testWidgets('keeps a usable address and refuses another', (tester) async {
    final farm = Farm(Store.memory(), clock: () => DateTime(2026, 12, 30));
    await tester.pumpWidget(MaterialApp(home: IntegrationsPage(farm: farm)));
    await tester.enterText(find.byType(TextField), 'http://example.org');
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(farm.agencyAddress, isEmpty);
    const address = 'https://example.org/wfs?typeNames=a_{year}';
    await tester.enterText(find.byType(TextField), address);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(farm.agencyAddress, address);
    expect(Farm(farm.store).agencyAddress, address);
  });
}
