import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/ui/home/add_sheet.dart';
import 'package:miedza/ui/fields/fields_page.dart';

void main() {
  testWidgets('a restricted account is offered only what it may do', (
    tester,
  ) async {
    final farm = Farm(Store.memory());
    expect(farm.seesMoney, isTrue);
    await tester.pumpWidget(MaterialApp(home: FieldsPage(farm: farm)));
    expect(find.text('Działkę'), findsOneWidget);

    farm.store.setLocal('role', 'viewer');
    await tester.pumpWidget(MaterialApp(home: FieldsPage(farm: farm)));
    await tester.pumpAndSettle();
    expect(find.text('Działkę'), findsNothing);
    expect(canAddAnything(farm), isFalse);
    expect(farm.seesMoney, isFalse);

    farm.store.setLocal('role', 'worker');
    farm.store.setLocal('grants', 'work,note');
    expect(canAddAnything(farm), isTrue);
    expect(farm.can('parcel'), isFalse);
    expect(farm.mayRemove('work'), isFalse);
    farm.store.close();
  });
}
