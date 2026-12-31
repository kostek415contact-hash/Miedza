import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/ui/common/widgets.dart';

void main() {
  testWidgets('a long list grows by parts', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Paged(
              items: List.generate(100, (i) => i),
              builder: (i) => Text('entry $i'),
            ),
          ),
        ),
      ),
    );
    expect(find.text('entry 39'), findsOneWidget);
    expect(find.text('entry 40'), findsNothing);
    await tester.scrollUntilVisible(find.byType(TextButton), 500);
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    expect(find.text('entry 79'), findsOneWidget);
    expect(find.text('entry 80'), findsNothing);
  });
}
