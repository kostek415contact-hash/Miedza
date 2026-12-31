import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/l10n/strings.dart';
import 'package:miedza/ui/demo_shell.dart';
import 'package:miedza/ui/herd_plan.dart';
import 'package:miedza/ui/kit.dart';
import 'package:miedza/ui/tour_screens.dart';

void main() {
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  for (final size in [const Size(390, 800), const Size(1280, 800)]) {
    testWidgets('every guide starts on the example at ${size.width.round()}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      expect(tourScreens.keys, unorderedEquals(tours.keys));
      for (final MapEntry(:key, :value) in tourScreens.entries) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(key),
            home: DemoShell(page: value, tour: key),
          ),
        );
        await settle(tester);
        expect(tester.takeException(), isNull, reason: key);
        // the card of the first step is up, and every step has its texts
        expect(find.text(t('tour.screens')), findsOneWidget, reason: key);
        for (final id in tours[key]!) {
          for (final part in ['title', 'text']) {
            expect(t('tour.$id.$part'), isNot(startsWith('tour.')));
          }
        }
        var steps = 0;
        while (find.text(t('tour.done')).evaluate().isEmpty && steps++ < 12) {
          await tester.tap(find.text(t('tour.next')).last);
          await settle(tester);
          expect(tester.takeException(), isNull, reason: '$key $steps');
        }
        await tester.tap(find.text(t('tour.done')).last);
        await settle(tester);
      }
    });
  }

  testWidgets('the guide leads from the own screen to the example', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2026, 12, 31));
    await tester.pumpWidget(MaterialApp(home: HerdPlanPage(farm: farm)));
    // an empty barn has nothing to point at but the menu
    await tester.tap(find.byTooltip(t('tour.open')));
    await settle(tester);
    await tester.tap(find.text(t('tour.example')));
    await settle(tester);
    expect(find.text(t('demo.banner')), findsOneWidget);
    expect(find.text('Malina'), findsWidgets);
    // from there to another screen, still on the made-up farm
    await tester.tap(find.text(t('tour.screens')));
    await settle(tester);
    await tester.tap(find.widgetWithText(ListTile, t('tour.screen.milk')));
    await settle(tester);
    expect(find.text(t('tour.milk.kind.title')), findsOneWidget);
    expect(find.text(t('demo.banner')), findsOneWidget);
    expect(farm.animals, isEmpty);
  });
}
