import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/data/maps/outside.dart';
import 'package:miedza/l10n/strings.dart';
import 'package:miedza/ui/settings/integrations_page.dart';

import 'dart:typed_data';

void main() {
  Future<Farm> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2026, 12, 30));
    await tester.pumpWidget(MaterialApp(home: IntegrationsPage(farm: farm)));
    return farm;
  }

  testWidgets('keeps a usable address and refuses another', (tester) async {
    final farm = await open(tester);
    await tester.tap(find.text(t('integrations.arimr')));
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextField, t('integrations.address'));
    final save = find.widgetWithText(FilledButton, t('integrations.save'));
    await tester.enterText(field, 'http://example.org');
    await tester.tap(save);
    await tester.pump();
    expect(farm.agencyAddress, isEmpty);
    const address = 'https://example.org/wfs?typeNames=a_{year}';
    await tester.enterText(field, address);
    await tester.tap(save);
    await tester.pump();
    expect(farm.agencyAddress, address);
    expect(Farm(farm.store).agencyAddress, address);
  });

  testWidgets('does not keep codes which the service refuses', (tester) async {
    final before = postRequest;
    addTearDown(() => postRequest = before);
    postRequest = (_, _, _, [_]) async => (401, Uint8List(0));
    final farm = await open(tester);
    await tester.tap(find.text(t('integrations.ndvi_connect')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Client ID'), 'a');
    await tester.enterText(
      find.widgetWithText(TextField, 'Client secret'),
      'b',
    );
    await tester.tap(find.widgetWithText(FilledButton, t('ndvi.save')));
    await tester.pumpAndSettle();
    expect(find.text(t('ndvi.wrong')), findsOneWidget);
    expect(farm.store.local('copernicus'), isEmpty);
  });
}
