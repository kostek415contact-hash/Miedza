import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/farm.dart';
import 'package:miedza/data/store.dart';
import 'package:miedza/data/sync.dart';
import 'package:miedza/data/sync_status.dart';
import 'package:miedza/ui/fertilisation_list.dart';
import 'package:miedza/ui/info_pages.dart';
import 'package:miedza/ui/notes_page.dart';
import 'package:miedza/ui/photo_pages.dart';
import 'package:miedza/ui/roles_page.dart';

/// Pages which no other test opens: they must at least build on a narrow phone.
void main() {
  testWidgets('pages build on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 3, 1));
    final sync = Sync(farm);
    for (final page in [
      const NormsPage(),
      SettingsPage(
        farm: farm,
        sync: SyncStatus(sync, idle: () => true),
      ),
      PhotosPage(farm: farm),
      NoteForm(farm: farm),
      RolesPage(sync: sync),
      Scaffold(
        body: Builder(
          builder: (context) =>
              ListView(children: fertilisationList(context, farm)),
        ),
      ),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(home: page));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull, reason: '$page');
    }
  });
}
