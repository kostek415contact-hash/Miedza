import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/l10n/strings.dart';
import 'package:miedza/ui/demo_shell.dart';
import 'package:miedza/ui/guide_page.dart';

void main() {
  for (final size in [const Size(390, 800), const Size(1280, 800)]) {
    testWidgets('every example opens at ${size.width.round()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final farm = Farm(Store.memory(), clock: () => DateTime(2026, 12, 31));
      final topics = [for (final g in guideGroups) ...g.$2];
      for (final topic in topics) {
        await tester.pumpWidget(
          MaterialApp(
            home: DemoShell(
              key: ValueKey(topic.id),
              page: topic.demo ?? topic.page,
            ),
          ),
        );
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull, reason: topic.id);
        expect(find.text(t('demo.banner')), findsOneWidget);
        // every topic has all of its texts
        for (final part in ['title', 'path', 'steps']) {
          expect(t('guide.${topic.id}.$part'), isNot(startsWith('guide.')));
        }
      }
      // the made-up records never reach the user's own
      expect(farm.animals, isEmpty);
      expect(farm.allParcels, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    });
  }

  testWidgets('a topic is found and tried', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2026, 12, 31));
    await tester.pumpWidget(MaterialApp(home: GuidePage(farm: farm)));
    await tester.enterText(find.byType(TextField), 'udoj');
    await tester.pumpAndSettle();
    final demo = find.text(t('guide.demo'));
    await tester.ensureVisible(demo.first);
    await tester.tap(demo.first);
    await tester.pumpAndSettle();
    expect(find.text('Malina'), findsWidgets);
    await tester.tap(find.text(t('demo.close')));
    await tester.pumpAndSettle();
    expect(find.text(t('guide.about')), findsOneWidget);
    expect(farm.animals, isEmpty);
  });
}
