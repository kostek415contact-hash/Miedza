import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/l10n/strings.dart';
import 'package:miedza/ui/animals/herd_plan.dart';
import 'package:miedza/ui/common/kit.dart';
import 'package:miedza/ui/guide/tour_screens.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Goes through the guide to its end and returns the steps seen.
Future<Set<String>> walk(WidgetTester tester) async {
  final seen = <String>{};
  for (var i = 0; i < 100; i++) {
    for (final tour in tours.values) {
      for (final (id, _) in tour) {
        if (find.text(t('tour.$id.title')).evaluate().isNotEmpty &&
            find.text(t('tour.$id.text')).evaluate().isNotEmpty) {
          seen.add(id);
        }
      }
    }
    final button = find.byKey(const ValueKey('tour next'));
    if (button.evaluate().isEmpty) break;
    await tester.tap(button);
    await settle(tester);
    expect(tester.takeException(), isNull, reason: '$i after $seen');
  }
  return seen;
}

void main() {
  Future<void> open(WidgetTester tester, String tour, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        key: ValueKey(tour),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => startTour(context, tour),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await settle(tester);
    await settle(tester);
    expect(tester.takeException(), isNull, reason: tour);
  }

  test('every guide has a screen and every step its texts', () {
    expect(tourScreens.keys, unorderedEquals(tours.keys));
    for (final entry in tours.entries) {
      expect(t('tour.screen.${entry.key}'), isNot(startsWith('tour.')));
      for (final (id, into) in entry.value) {
        for (final part in ['title', 'text']) {
          expect(t('tour.$id.$part'), isNot(startsWith('tour.')));
        }
        if (into != null) expect(tours.keys, contains(into));
      }
    }
  });

  for (final size in [const Size(390, 800), const Size(1280, 800)]) {
    testWidgets('the whole walk at ${size.width.round()}', (tester) async {
      await open(tester, 'start', size);
      expect(find.text(t('demo.banner')), findsOneWidget);
      final seen = await walk(tester);
      final every = {
        for (final tour in tours.values)
          for (final (id, _) in tour) id,
      };
      // the menu at the foot of a screen is only there when it is opened alone
      // a phone has no map above the list, and asks for the product and the
      // day on later steps of the spraying
      final wide = size.width >= 900;
      expect(
        every.difference(seen).difference({
          'nav',
          if (!wide) ...['fields.map', 'spray.product', 'spray.date'],
        }),
        isEmpty,
      );
      // the example is left when the guide ends
      expect(find.text(t('demo.banner')), findsNothing);
      expect(find.text('go'), findsOneWidget);
    });
  }

  testWidgets('every guide starts and ends alone', (tester) async {
    for (final tour in tours.keys) {
      await open(tester, tour, const Size(390, 800));
      await tester.tap(find.text(t('tour.end')));
      await settle(tester);
      expect(find.text(t('demo.banner')), findsNothing, reason: tour);
      expect(tester.takeException(), isNull, reason: tour);
    }
  });

  testWidgets('the guide of the own screen runs on the example', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2026, 12, 31));
    await tester.pumpWidget(MaterialApp(home: HerdPlanPage(farm: farm)));
    await tester.tap(find.byTooltip(t('tour.open')));
    await settle(tester);
    await settle(tester);
    expect(find.text(t('demo.banner')), findsOneWidget);
    expect(find.text('Malina'), findsWidgets);
    await tester.tap(find.text(t('tour.end')));
    await settle(tester);
    expect(find.text(t('demo.banner')), findsNothing);
    expect(farm.animals, isEmpty);
  });
}
