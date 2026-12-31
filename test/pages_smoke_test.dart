import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/data/sync/sync.dart';
import 'package:miedza/data/sync/sync_status.dart';
import 'package:miedza/domain/animals/animals.dart';
import 'package:miedza/domain/animals/herd.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/records/preset.dart';
import 'package:miedza/ui/animals/animal_card.dart';
import 'package:miedza/ui/animals/animal_pages.dart';
import 'package:miedza/ui/records/barcode_page.dart';
import 'package:miedza/ui/animals/feed_page.dart';
import 'package:miedza/ui/animals/herd_moves_page.dart';
import 'package:miedza/ui/fields/outside_page.dart';
import 'package:miedza/ui/rotation/rotation_page.dart';
import 'package:miedza/ui/records/fertilisation_list.dart';
import 'package:miedza/ui/settings/info_pages.dart';
import 'package:miedza/ui/office/law_page.dart';
import 'package:miedza/ui/settings/about_page.dart';
import 'package:miedza/ui/settings/terms_page.dart';
import 'package:miedza/ui/assistant/assistant_page.dart';
import 'package:miedza/ui/records/notes_page.dart';
import 'package:miedza/ui/fields/photo_pages.dart';
import 'package:miedza/ui/settings/roles_page.dart';

/// Pages which no other test opens: they must at least build on a narrow phone.
void main() {
  testWidgets('pages build on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 3, 1));
    final sync = Sync(farm);
    farm
      ..saveParcel(
        const Parcel(
          id: 'p',
          number: '236',
          area: 100,
          cadastralId: '302807_2.0026.236',
          outline: 'POLYGON((17 52,17.001 52,17.001 52.001,17 52.001,17 52))',
        ),
      )
      ..saveBuilding(
        const Building(
          id: 'b',
          name: 'Obora',
          species: Species.cattle,
          rows: 1,
          perRow: 4,
        ),
      )
      ..saveAnimal(
        const Animal(
          id: 'PL1',
          kind: HerdKind.cow,
          tag: 'PL1',
          owner: 'o',
          toBuilding: 'b',
          toPlace: 's1',
        ),
      )
      ..savePreset(
        const Preset(id: 'o', form: 'herd_owner', name: 'Jan', data: {}),
      )
      ..savePreset(
        const Preset(
          id: 'mix',
          form: 'feed_recipe',
          name: 'Dla krów',
          data: {
            'mixer': 500,
            'daily': 200,
            'parts': [
              {'name': 'Śruta jęczmienna', 'percent': 70},
              {'name': 'Makuch rzepakowy', 'percent': 30},
            ],
          },
        ),
      );
    for (final page in [
      const NormsPage(),
      const AboutPage(),
      const TermsPage(),
      const TermsPage(privacy: true),
      AssistantPage(farm: farm),
      SettingsPage(
        farm: farm,
        sync: SyncStatus(sync, idle: () => true),
      ),
      PhotosPage(farm: farm),
      NoteForm(farm: farm),
      RolesPage(sync: sync),
      OutsidePage(farm: farm),
      FeedMixPage(farm: farm),
      MixForm(farm: farm),
      MixBatchPage(farm: farm, id: 'mix'),
      MixValuesPage(farm: farm),
      FodderPage(farm: farm),
      OwnersPage(farm: farm),
      MovesPage(farm: farm, animal: 'PL1'),
      BarcodePage(farm: farm),
      RotationSettingsPage(farm: farm),
      AnimalDataForm(farm: farm, species: Species.cattle),
      AnimalForm(farm: farm),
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
