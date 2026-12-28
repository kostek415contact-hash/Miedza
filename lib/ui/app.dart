import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/notifier.dart';
import '../data/sync.dart';
import '../data/sync_status.dart';
import '../l10n/strings.dart';
import 'animal_pages.dart';
import 'fields_page.dart';
import 'history_page.dart';
import 'info_pages.dart';
import 'records_page.dart';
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
  int _index = 0;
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

  static const _icons = [
    Icons.grass,
    Icons.water_drop,
    Icons.history,
    Icons.pets,
    Icons.settings,
  ];
  static const _labels = [
    'nav.fields',
    'nav.records',
    'nav.history',
    'nav.animals',
    'nav.settings',
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.farm,
    builder: (context, _) {
      final farm = widget.farm;
      final page = [
        FieldsPage(farm: farm),
        RecordsPage(farm: farm),
        HistoryPage(farm: farm),
        AnimalsPage(farm: farm),
        SettingsPage(farm: farm, sync: _sync),
      ][_index];
      void select(int i) => setState(() => _index = i);
      final body = Column(
        children: [
          SyncBar(status: _sync),
          Expanded(child: page),
        ],
      );
      if (MediaQuery.sizeOf(context).width >= 800) {
        return Scaffold(
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: _index,
                onDestinationSelected: select,
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (var i = 0; i < _labels.length; i++)
                    NavigationRailDestination(
                      icon: Icon(_icons[i]),
                      label: Text(t(_labels[i])),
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
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: select,
          destinations: [
            for (var i = 0; i < _labels.length; i++)
              NavigationDestination(
                icon: Icon(_icons[i]),
                label: t(_labels[i]),
              ),
          ],
        ),
      );
    },
  );
}
