import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/notifier.dart';
import '../data/sync.dart';
import '../data/sync_status.dart';
import '../l10n/strings.dart';
import 'add_sheet.dart';
import 'animal_pages.dart';
import 'farm_icons.dart';
import 'fields_page.dart';
import 'journal_page.dart';
import 'lock_gate.dart';
import 'map_page.dart';
import 'more_page.dart';
import 'start_page.dart';
import 'sync_bar.dart';
import 'theme.dart';
import 'update_dialog.dart';
import 'warehouse_page.dart';

class MiedzaApp extends StatelessWidget {
  const MiedzaApp({super.key, required this.farm, this.checkUpdates = false});

  final Farm farm;

  /// Off in tests, which have no network.
  final bool checkUpdates;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) => MaterialApp(
      title: 'Miedza',
      debugShowCheckedModeBanner: false,
      theme: themes[farm.theme] ?? themes['forest'],
      locale: const Locale('pl'),
      supportedLocales: const [Locale('pl')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => LockGate(farm: farm, child: child!),
      home: _Shell(farm: farm, checkUpdates: checkUpdates),
    ),
  );
}

class _Shell extends StatefulWidget {
  const _Shell({required this.farm, required this.checkUpdates});

  final Farm farm;
  final bool checkUpdates;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  _Place _place = _Place.start;

  /// Where "back" leads from fields and the journal: they are opened from
  /// "More" on the phone.
  _Place _from = _Place.start;

  late final _sync = SyncStatus(
    Sync(widget.farm),
    idle: () => mounted && !Navigator.of(context).canPop(),
  );
  late final AppLifecycleListener _lifecycle;
  Notifier? _notifier;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _sync.resume();
        // days have passed: the list of notifications moves on
        _notifier?.refresh();
      },
      onHide: _sync.flush,
    );
    // off in tests, like the update check
    if (widget.checkUpdates && PhoneNotifications.supported) {
      _notifier = Notifier(widget.farm, PhoneNotifications())..start();
    }
    if (widget.checkUpdates) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _sync.start());
    }
    if (widget.checkUpdates && widget.farm.autoUpdate) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => checkForUpdate(context, widget.farm),
      );
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _notifier?.dispose();
    _sync.dispose();
    super.dispose();
  }

  void _go(_Place place) => setState(() {
    _from = _place == _Place.more ? _Place.more : _Place.start;
    _place = place;
  });

  void _back() => _go(_from);

  static const _icons = {
    _Place.start: 'harvest',
    _Place.fields: 'field',
    _Place.barn: 'cow',
    _Place.stock: 'store',
    _Place.journal: 'receipt',
    _Place.map: 'map',
  };

  static Widget _icon(_Place place) => switch (_icons[place]) {
    final String name => Builder(builder: (_) => FarmIcon(name, size: 28)),
    null => const Icon(Icons.grid_view),
  };

  static String _label(_Place place) => t(switch (place) {
    _Place.start => 'nav.start',
    _Place.fields => 'nav.fields',
    _Place.barn => 'nav.barn',
    _Place.stock => 'nav.stock',
    _Place.journal => 'nav.journal',
    _Place.map => 'map.title',
    _Place.more => 'nav.more',
  });

  Widget _page(Farm farm) => switch (_place) {
    _Place.start => StartPage(farm: farm),
    _Place.fields => FieldsPage(farm: farm),
    _Place.barn => AnimalsPage(farm: farm),
    _Place.stock => WarehousePage(farm: farm),
    _Place.journal => JournalPage(farm: farm),
    _Place.map => MapPage(farm: farm),
    _Place.more => MorePage(
      farm: farm,
      sync: _sync,
      onFields: () => _go(_Place.fields),
      onJournal: () => _go(_Place.journal),
    ),
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.farm,
    builder: (context, _) {
      final farm = widget.farm;
      final wide = MediaQuery.sizeOf(context).width >= 800;
      // prices stay hidden from accounts without them
      if (_place == _Place.stock && !farm.seesMoney) _place = _Place.start;
      final body = Column(
        children: [
          SyncBar(status: _sync),
          Expanded(child: _page(farm)),
        ],
      );
      final colors = Theme.of(context).colorScheme;
      final add = _place == _Place.journal && canAddAnything(farm)
          ? FloatingActionButton(
              tooltip: t('add.action'),
              backgroundColor: colors.tertiary,
              foregroundColor: colors.onTertiary,
              shape: const CircleBorder(),
              onPressed: () => showAddSheet(context, farm),
              child: const Icon(Icons.add, size: 32),
            )
          : null;
      final Widget scaffold;
      if (wide) {
        final places = [
          for (final p in _Place.values)
            if (p != _Place.stock || farm.seesMoney) p,
        ];
        scaffold = Scaffold(
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: places.indexOf(_place),
                onDestinationSelected: (i) => _go(places[i]),
                labelType: NavigationRailLabelType.all,
                indicatorColor: colors.secondaryContainer,
                scrollable: true,
                destinations: [
                  for (final p in places)
                    NavigationRailDestination(
                      icon: _icon(p),
                      label: Text(_label(p)),
                    ),
                ],
              ),
              Expanded(child: body),
            ],
          ),
          floatingActionButton: add,
        );
      } else {
        final Widget bar;
        if (_place == _Place.start) {
          bar = Row(
            children: [
              for (final p in [
                _Place.barn,
                if (farm.seesMoney) _Place.stock,
                _Place.more,
              ]) ...[
                if (p != _Place.barn) const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _go(p),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(64),
                      padding: const EdgeInsets.all(4),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _icon(p),
                        Text(
                          _label(p),
                          maxLines: 1,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          );
        } else {
          bar = OutlinedButton.icon(
            onPressed: _back,
            icon: const Icon(Icons.arrow_back),
            label: Text(t('nav.back')),
          );
        }
        scaffold = Scaffold(
          body: body,
          floatingActionButton: add,
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              child: bar,
            ),
          ),
        );
      }
      return PopScope(
        canPop: _place == _Place.start,
        onPopInvokedWithResult: (done, _) {
          if (!done) _back();
        },
        child: scaffold,
      );
    },
  );
}

/// The places of the app, in the order of the wide menu.
enum _Place { start, fields, barn, stock, journal, map, more }
