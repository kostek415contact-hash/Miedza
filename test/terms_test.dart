import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/l10n/pl.dart';
import 'package:miedza/l10n/strings.dart';
import 'package:miedza/ui/settings/terms_page.dart';

void main() {
  test('every part of the terms has its text', () {
    for (final key in termsKeys()) {
      expect(polish, contains(key));
    }
  });

  testWidgets('asks once and remembers the answer', (tester) async {
    final farm = Farm(Store.memory());
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const Scaffold();
          },
        ),
      ),
    );
    askForTerms(context, farm);
    await tester.pumpAndSettle();
    // without the box ticked the button does nothing
    await tester.tap(find.text(t('terms.accept')));
    await tester.pumpAndSettle();
    expect(farm.store.local('terms'), isNot(termsVersion));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text(t('terms.accept')));
    await tester.pumpAndSettle();
    expect(farm.store.local('terms'), termsVersion);
    askForTerms(context, farm);
    await tester.pumpAndSettle();
    expect(find.text(t('terms.accept')), findsNothing);
  });
}
