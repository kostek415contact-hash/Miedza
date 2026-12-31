import 'application_summary.dart';

import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/notifier.dart';
import '../data/sync_status.dart';
import '../l10n/strings.dart';
import 'add_sheet.dart';
import 'barcode_page.dart';
import 'deadline_pages.dart';
import 'documents_page.dart';
import 'duties_page.dart';
import 'market_page.dart';
import 'spots_page.dart';
import 'spray_window_page.dart';
import 'farm_icons.dart';
import 'feed_page.dart';
import 'history_page.dart';
import 'info_pages.dart';
import 'integrations_page.dart';
import 'machines_page.dart';
import 'map_page.dart';
import 'notify_page.dart';
import 'outside_page.dart';
import 'photo_pages.dart';
import 'plan_page.dart';
import 'profit_page.dart';
import 'records_page.dart';
import 'rotation_page.dart';
import 'security_page.dart';
import 'soil_pages.dart';
import 'sync_page.dart';
import 'update_dialog.dart';
import 'warehouse_page.dart';
import 'widgets.dart';

/// Every other part of the app, in four drawers.
class MorePage extends StatelessWidget {
  const MorePage({
    super.key,
    required this.farm,
    required this.sync,
    required this.onFields,
    required this.onJournal,
  });

  final Farm farm;
  final SyncStatus sync;

  /// Fields and the journal are places of the shell and stay up to date.
  final VoidCallback onFields, onJournal;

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
      appBar: AppBar(
        title: Text(
          t(
            MediaQuery.sizeOf(context).width >= 800
                ? 'nav.settings'
                : 'nav.more',
          ),
        ),
      ),
      body: PageBody(
        children: [
          if (farm.seesMoney)
            _Drawer(
              title: t('more.money'),
              icon: 'receipt',
              open: true,
              tiles: [
                tile(
                  '',
                  Icons.sell_outlined,
                  'sale.title',
                  () => SalesPage(farm: farm),
                ),
                tile(
                  '',
                  Icons.shopping_basket_outlined,
                  'shop.title',
                  () => ShoppingPage(farm: farm),
                ),
                tile(
                  '',
                  Icons.payments_outlined,
                  'duty.money',
                  () => MoneyDutiesPage(farm: farm),
                ),
                tile(
                  '',
                  Icons.savings_outlined,
                  'profit.title',
                  () => ProfitPage(farm: farm),
                ),
                tile(
                  '',
                  Icons.receipt_long,
                  'paper.title',
                  () => DocumentsPage(farm: farm),
                ),
                tile(
                  '',
                  Icons.qr_code_scanner,
                  'scan.title',
                  () => BarcodePage(farm: farm),
                ),
                tile(
                  '',
                  Icons.blender_outlined,
                  'mix.title',
                  () => FeedMixPage(farm: farm),
                ),
                tile(
                  '',
                  Icons.inventory_2_outlined,
                  'stock.title',
                  () => WarehousePage(farm: farm),
                ),
                tile(
                  '',
                  Icons.download,
                  'export.title',
                  () => ExportPage(farm: farm),
                ),
              ],
            ),
          _Drawer(
            title: t('more.fields'),
            icon: 'map',
            open: !farm.seesMoney,
            tiles: [
              MenuTile(icon: 'field', label: t('nav.fields'), onTap: onFields),
              MenuTile(
                icon: 'receipt',
                label: t('nav.journal'),
                onTap: onJournal,
              ),
              tile('map', null, 'map.title', () => MapPage(farm: farm)),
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
              if (farm.sees('photo') || farm.sees('note'))
                tile(
                  'cam',
                  null,
                  'fieldnotes.title',
                  () => PhotosPage(farm: farm),
                ),
              tile(
                'harvest',
                null,
                'history.title',
                () => HistoryPage(farm: farm),
              ),
            ],
          ),
          _Drawer(
            title: t('more.work'),
            icon: 'tractor',
            open: false,
            tiles: [
              tile(
                '',
                Icons.event,
                'due.title',
                () => DeadlinesPage(farm: farm),
              ),
              if (farm.sees('machine'))
                tile(
                  '',
                  Icons.agriculture,
                  'machine.title',
                  () => MachinesPage(farm: farm),
                ),
              tile(
                '',
                Icons.cloud_outlined,
                'outside.title',
                () => OutsidePage(farm: farm),
              ),
              tile(
                '',
                Icons.cloud_outlined,
                'spray.title',
                () => SprayWindowPage(farm: farm),
              ),
              tile(
                '',
                Icons.add_location_alt_outlined,
                'spot.title',
                () => SpotsPage(farm: farm),
              ),
              tile(
                '',
                Icons.report_outlined,
                'spot.damage',
                () => SpotsPage(farm: farm, damage: true),
              ),
              tile(
                '',
                Icons.bar_chart,
                'variety.title',
                () => VarietiesPage(farm: farm),
              ),
              tile(
                '',
                Icons.verified_outlined,
                'duty.inspection',
                () => InspectionPage(farm: farm),
              ),
              tile(
                '',
                Icons.menu_book_outlined,
                'norms.title',
                () => const NormsPage(),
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
            ],
          ),
          _Drawer(
            title: t('more.settings'),
            icon: Icons.settings_outlined,
            open: false,
            tiles: [
              tile('', Icons.sync, 'sync.title', () => SyncPage(status: sync)),
              if (farm.can('crop'))
                tile(
                  '',
                  Icons.hub_outlined,
                  'integrations.title',
                  () => IntegrationsPage(farm: farm),
                ),
              tile(
                '',
                Icons.lock_outline,
                'security.title',
                () => SecurityPage(sync: sync.sync),
              ),
              tile(
                '',
                Icons.settings_outlined,
                'nav.settings',
                () => SettingsPage(farm: farm, sync: sync),
              ),
            ],
          ),
          if (farm.applicationOf(farm.season) case final info?)
            Card(
              child: ListTile(
                minTileHeight: 68,
                leading: const Icon(Icons.description_outlined, size: 30),
                title: Text(t('application.title', {'season': info.season})),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(),
                      body: PageBody(children: [ApplicationSummary(info)]),
                    ),
                  ),
                ),
              ),
            ),
          // in sight without opening a drawer
          Card(
            child: ListTile(
              minTileHeight: 68,
              leading: const Icon(Icons.system_update, size: 30),
              title: Text(
                t('update.page'),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => UpdatesPage(farm: farm),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One drawer: a large row that opens to its tiles.
class _Drawer extends StatelessWidget {
  const _Drawer({
    required this.title,
    required this.icon,
    required this.tiles,
    required this.open,
  });

  final String title;

  /// A [FarmIcon] name or a Material [IconData].
  final Object icon;
  final List<Widget> tiles;
  final bool open;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      initiallyExpanded: open,
      shape: const Border(),
      collapsedShape: const Border(),
      minTileHeight: 68,
      leading: switch (icon) {
        final IconData data => Icon(data, size: 30),
        final name => FarmIcon(name as String, size: 30),
      },
      title: Text(
        title,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      children: [TileGrid(children: tiles)],
    ),
  );
}
