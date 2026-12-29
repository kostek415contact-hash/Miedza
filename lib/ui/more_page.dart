import 'rotation_page.dart';

import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/notifier.dart';
import '../data/sync_status.dart';
import '../l10n/strings.dart';
import 'add_sheet.dart';
import 'deadline_pages.dart';
import 'documents_page.dart';
import 'machines_page.dart';
import 'notes_page.dart';
import 'profit_page.dart';
import 'warehouse_page.dart';
import 'history_page.dart';
import 'info_pages.dart';
import 'map_page.dart';
import 'notify_page.dart';
import 'photo_pages.dart';
import 'plan_page.dart';
import 'records_page.dart';
import 'soil_pages.dart';
import 'security_page.dart';
import 'sync_page.dart';
import 'widgets.dart';

/// Every part of the app that has no place on the bottom bar.
class MorePage extends StatelessWidget {
  const MorePage({super.key, required this.farm, required this.sync});

  final Farm farm;
  final SyncStatus sync;

  @override
  Widget build(BuildContext context) {
    Widget tile(
      String icon,
      IconData? material,
      String key,
      Widget Function() page,
    ) => MenuTile(
      icon: material ?? icon,
      label: t(key),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          // a pushed page has to follow the records by itself
          builder: (_) =>
              ListenableBuilder(listenable: farm, builder: (_, _) => page()),
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(t('nav.more'))),
      body: PageBody(
        children: [
          TileGrid(
            children: [
              tile('map', null, 'map.title', () => MapPage(farm: farm)),
              tile(
                '',
                Icons.event,
                'due.title',
                () => DeadlinesPage(farm: farm),
              ),
              tile(
                '',
                Icons.fact_check_outlined,
                'nav.records',
                () => RecordsPage(farm: farm),
              ),
              tile(
                'seed',
                null,
                'rotation.title',
                () => RotationPage(farm: farm),
              ),
              tile('spread', null, 'plan.title', () => PlanPage(farm: farm)),
              tile('field', null, 'soil.title', () => SoilPage(farm: farm)),
              if (farm.seesMoney)
                tile(
                  '',
                  Icons.inventory_2_outlined,
                  'stock.title',
                  () => WarehousePage(farm: farm),
                ),
              if (farm.seesMoney)
                tile(
                  '',
                  Icons.receipt_long,
                  'paper.title',
                  () => DocumentsPage(farm: farm),
                ),
              if (farm.seesMoney)
                tile(
                  '',
                  Icons.savings_outlined,
                  'profit.title',
                  () => ProfitPage(farm: farm),
                ),
              if (farm.sees('machine'))
                tile(
                  '',
                  Icons.agriculture,
                  'machine.title',
                  () => MachinesPage(farm: farm),
                ),
              if (farm.sees('note'))
                tile('', Icons.mic, 'note.title', () => NotesPage(farm: farm)),
              if (farm.sees('photo'))
                tile('cam', null, 'photo.title', () => PhotosPage(farm: farm)),
              tile(
                'harvest',
                null,
                'history.title',
                () => HistoryPage(farm: farm),
              ),
              tile(
                '',
                Icons.download,
                'export.title',
                () => ExportPage(farm: farm),
              ),
              tile('', Icons.sync, 'sync.title', () => SyncPage(status: sync)),
              tile(
                '',
                Icons.lock_outline,
                'security.title',
                () => SecurityPage(sync: sync.sync),
              ),
              tile(
                '',
                Icons.notifications_outlined,
                'notify.title',
                () => NotifyPage(
                  farm: farm,
                  sink: PhoneNotifications.supported
                      ? PhoneNotifications()
                      : null,
                ),
              ),
              tile(
                '',
                Icons.menu_book_outlined,
                'norms.title',
                () => const NormsPage(),
              ),
              tile(
                '',
                Icons.settings_outlined,
                'nav.settings',
                () => SettingsPage(farm: farm, sync: sync),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
