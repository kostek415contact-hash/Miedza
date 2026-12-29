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
import 'sync_bar.dart';
import 'theme.dart';
import 'update_dialog.dart';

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
  /// Fields are where the app starts.
  int _index = 1;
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

  /// Icon (a [FarmIcon] name or Material data) and label of each place.
  static const _places = <(Object, String)>[
    (Icons.menu_book_outlined, 'nav.journal'),
    ('field', 'nav.fields'),
    ('cow', 'nav.animals'),
    (Icons.grid_view, 'nav.more'),
    ('map', 'map.title'),
  ];

  static Widget _icon(Object icon) => switch (icon) {
    final IconData data => Icon(data),
    final name => Builder(builder: (_) => FarmIcon(name as String, size: 26)),
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.farm,
    builder: (context, _) {
      final farm = widget.farm;
      final wide = MediaQuery.sizeOf(context).width >= 800;
      // the map has its own place only beside the wide menu
      if (!wide && _index == 4) _index = 1;
      final page = [
        JournalPage(farm: farm),
        FieldsPage(farm: farm),
        AnimalsPage(farm: farm),
        MorePage(farm: farm, sync: _sync),
        MapPage(farm: farm),
      ][_index];
      void select(int i) => setState(() => _index = i);
      final body = Column(
        children: [
          SyncBar(status: _sync),
          Expanded(child: page),
        ],
      );
      final colors = Theme.of(context).colorScheme;
      final canAdd = canAddAnything(farm);
      final add = FloatingActionButton(
        tooltip: t('add.action'),
        backgroundColor: colors.tertiary,
        foregroundColor: colors.onTertiary,
        shape: const CircleBorder(),
        onPressed: () => showAddSheet(context, farm),
        child: const Icon(Icons.add, size: 32),
      );
      if (wide) {
        return Scaffold(
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: _index,
                onDestinationSelected: select,
                labelType: NavigationRailLabelType.all,
                indicatorColor: colors.secondaryContainer,
                leading: canAdd ? add : null,
                destinations: [
                  for (final (icon, label) in _places)
                    NavigationRailDestination(
                      icon: _icon(icon),
                      label: Text(t(label)),
                    ),
                ],
              ),
              Expanded(child: body),
            ],
          ),
        );
      }
      return Scaffold(
        body: body,
        floatingActionButton: canAdd ? add : null,
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        bottomNavigationBar: BottomAppBar(
          height: 72,
          padding: EdgeInsets.zero,
          color: colors.surfaceContainer,
          child: Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                // room for the round button in the middle
                if (i == 2) const SizedBox(width: 72),
                Expanded(
                  child: InkResponse(
                    onTap: () => select(i),
                    child: IconTheme(
                      data: IconThemeData(
                        color: i == _index
                            ? colors.primary
                            : colors.onSurfaceVariant,
                        size: 26,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _icon(_places[i].$1),
                          Text(
                            t(_places[i].$2),
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: i == _index
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: i == _index
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
