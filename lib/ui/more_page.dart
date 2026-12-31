import 'application_summary.dart';

import 'package:material_ui/material_ui.dart';

import 'about_page.dart';
import 'assistant_page.dart';
import 'law_page.dart';

import '../data/farm.dart';
import '../data/sync.dart';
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
import 'feed_page.dart';
import 'history_page.dart';
import 'info_pages.dart';
import 'integrations_page.dart';
import 'machines_page.dart';
import 'map_page.dart';
import 'notify_page.dart';
import 'organise_page.dart';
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
import 'widgets.dart';
import 'stage.dart';
import 'kit.dart';
import 'mock.dart';
import 'application_import.dart';

/// Every other part of the app, in four drawers.
class MorePage extends StatelessWidget {
  const MorePage({
    super.key,
    required this.farm,
    required this.sync,
    required this.onJournal,
  });

  /// The page over the made-up farm of the guide, which syncs with nobody.
  static Widget example(Farm farm) => MorePage(
    farm: farm,
    sync: SyncStatus(Sync(farm), idle: () => false),
    onJournal: () {},
  );

  final Farm farm;
  final SyncStatus sync;

  /// The journal is a place of the shell and stay up to date.
  final VoidCallback onJournal;

  @override
  Widget build(BuildContext context) {
    Widget group({required String title, required List<Widget> tiles}) => Group(
      title: title,
      child: TileGrid(children: tiles),
    );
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
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('nav.more')),
      ),
      body: PageBody(
        maxWidth: 1200,
        children: [
          _Columns(
            groups: [
              TourMark(
                'more.daily',
                child: group(
                  title: t('more.group.daily'),
                  tiles: [
                    if (aiOn(farm))
                      tile(
                        '',
                        Icons.assistant_outlined,
                        'assistant.title',
                        () => AssistantPage(farm: farm),
                      ),
                    tile(
                      '',
                      Icons.event,
                      'due.title',
                      () => DeadlinesPage(farm: farm),
                    ),
                    tile(
                      '',
                      Icons.cloud_outlined,
                      'more.weather',
                      () => SprayWindowPage(farm: farm),
                    ),
                    if (farm.sees('photo') || farm.sees('note'))
                      tile(
                        'cam',
                        null,
                        'fieldnotes.title',
                        () => PhotosPage(farm: farm),
                      ),
                    MenuTile(
                      icon: 'receipt',
                      label: t('nav.journal'),
                      onTap: onJournal,
                    ),
                  ],
                ),
              ),
              TourMark(
                'more.farm',
                child: group(
                  title: t('more.farm'),
                  tiles: [
                    tile(
                      '',
                      Icons.route_outlined,
                      'organise.title',
                      () => OrganisePage(farm: farm),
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
                      Icons.verified_outlined,
                      'more.documents',
                      () => InspectionPage(farm: farm),
                    ),
                    if (farm.seesMoney)
                      tile(
                        '',
                        Icons.download,
                        'more.export',
                        () => ExportPage(farm: farm),
                      ),
                    if (farm.can('parcel') && farm.can('crop'))
                      MenuTile(
                        icon: Icons.upload_file_outlined,
                        label: t('more.import'),
                        onTap: () => importApplication(context, farm),
                      ),
                  ],
                ),
              ),
              TourMark(
                'more.app',
                child: group(
                  title: t('more.app'),
                  tiles: [
                    tile(
                      '',
                      Icons.settings_outlined,
                      'nav.settings',
                      () => SettingsPage(farm: farm, sync: sync),
                    ),
                    tile(
                      '',
                      Icons.sync,
                      'sync.title',
                      () => SyncPage(status: sync),
                    ),
                    tile(
                      '',
                      Icons.system_update,
                      'update.page',
                      () => UpdatesPage(farm: farm),
                    ),
                    MenuTile(
                      icon: Icons.help_outline,
                      label: t('more.help'),
                      onTap: () => startTour(context, 'start'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          TourMark(
            'more.tools',
            child: Fold(
              title: t('more.tools'),
              children: [
                _Columns(
                  groups: [
                    if (farm.seesMoney)
                      group(
                        title: t('more.money'),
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
                            'feedmix.title',
                            () => FeedMixPage(farm: farm),
                          ),
                        ],
                      ),
                    group(
                      title: t('more.fields'),
                      tiles: [
                        tile(
                          'map',
                          null,
                          'map.title',
                          () => MapPage(farm: farm),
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
                        tile(
                          'spread',
                          null,
                          'plan.title',
                          () => PlanPage(farm: farm),
                        ),
                        tile(
                          'field',
                          null,
                          'soil.title',
                          () => SoilPage(farm: farm),
                        ),

                        tile(
                          'harvest',
                          null,
                          'history.title',
                          () => HistoryPage(farm: farm),
                        ),
                      ],
                    ),
                    group(
                      title: t('more.work'),
                      tiles: [
                        tile(
                          '',
                          Icons.satellite_alt_outlined,
                          'outside.title',
                          () => OutsidePage(farm: farm),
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
                          Icons.menu_book_outlined,
                          'norms.title',
                          () => const NormsPage(),
                        ),
                        tile(
                          '',
                          Icons.info_outline,
                          'about.title',
                          () => const AboutPage(),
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
                    group(
                      title: t('more.settings'),
                      tiles: [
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
                      ],
                    ),
                  ],
                ),
              ],
            ),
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
        ],
      ),
    );
  }
}

/// Groups under one another on a phone, in columns on a wide screen.
class _Columns extends StatelessWidget {
  const _Columns({required this.groups});

  final List<Widget> groups;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final count = box.maxWidth >= 1100 ? 3 : (box.maxWidth >= 640 ? 2 : 1);
      final width = (box.maxWidth - 16 * (count - 1)) / count;
      return Wrap(
        spacing: 16,
        children: [for (final g in groups) SizedBox(width: width, child: g)],
      );
    },
  );
}
