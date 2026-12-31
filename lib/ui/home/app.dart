import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/device/notifier.dart';
import '../../data/device/phone_widget.dart';
import '../../data/sync/sync.dart';
import '../../data/sync/sync_status.dart';
import '../../l10n/strings.dart';
import 'add_sheet.dart';
import '../animals/herd_plan.dart';
import '../common/farm_icons.dart';
import '../fields/fields_page.dart';
import '../records/journal_page.dart';
import 'lock_gate.dart';
import '../fields/map_page.dart';
import 'more_page.dart';
import 'start_page.dart';
import 'sync_bar.dart';
import '../settings/terms_page.dart';
import '../common/theme.dart';
import '../settings/update_dialog.dart';
import '../money/warehouse_page.dart';
import '../common/kit.dart';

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
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: farm.bigText
                ? TextScaler.linear(media.textScaler.scale(1) * 1.2)
                : media.textScaler,
            disableAnimations: media.disableAnimations || !farm.motion,
          ),
          child: LockGate(farm: farm, child: child!),
        );
      },
      home: _Shell(farm: farm, checkUpdates: checkUpdates),
    ),
  );
}

class _Shell extends StatefulWidget {
  const _Shell({
    required this.farm,
    required this.checkUpdates,
    this.open = _Place.start,
  });

  final Farm farm;
  final bool checkUpdates;
  final _Place open;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  late _Place _place = widget.open;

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
      feedPhoneWidget(widget.farm);
    }
    if (widget.checkUpdates) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _sync.start());
    }
    if (widget.checkUpdates) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // the terms come first, then news of a newer version
        await askForTerms(context, widget.farm);
        if (mounted && widget.farm.autoUpdate) {
          await checkForUpdate(context, widget.farm);
        }
      });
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
    // fields are a place of their own, also when opened from "More"
    _from = _place == _Place.more ? _Place.more : _Place.start;
    _place = place;
  });

  void _back() => _go(_from);

  static const _icons = {
    _Place.start: 'harvest',
    _Place.fields: 'field',
    _Place.barn: 'cow',
    _Place.stock: 'store',
  };

  /// The places of the bottom bar and of the side menu of a wide screen.
  static const _menu = [
    _Place.start,
    _Place.fields,
    _Place.barn,
    _Place.stock,
    _Place.more,
  ];

  static Widget _icon(_Place place, Color color) => switch (_icons[place]) {
    final String name => FarmIcon(name, size: 28, color: color),
    null => Icon(Icons.grid_view, size: 28, color: color),
  };

  static String _label(_Place place) => t(switch (place) {
    _Place.start => 'nav.start',
    _Place.fields => 'nav.fields',
    _Place.barn => 'nav.barn',
    _Place.stock => 'nav.stock',
    _ => 'nav.more',
  });

  /// One place of the menu; the chosen one stands out.
  Widget _entry(_Place place, _Place chosen, {required bool side}) {
    final colors = Theme.of(context).colorScheme;
    final on = place == chosen;
    final ink = on ? colors.onPrimary : colors.onSurface;
    final label = Text(
      _label(place),
      maxLines: 1,
      style: TextStyle(
        fontSize: side ? 18 : 13,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
    );
    return TourMark(
      'nav.${place.name}',
      child: Semantics(
        button: true,
        selected: on,
        child: AnimatedContainer(
          duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 200,
          ),
          decoration: BoxDecoration(
            color: on ? colors.primary : colors.primary.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _go(place),
              child: side
                  ? Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          _icon(place, ink),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FittedBox(
                              alignment: Alignment.centerLeft,
                              fit: BoxFit.scaleDown,
                              child: label,
                            ),
                          ),
                        ],
                      ),
                    )
                  : SizedBox(
                      height: 60,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _icon(place, ink),
                          FittedBox(fit: BoxFit.scaleDown, child: label),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _page(Farm farm) => switch (_place) {
    _Place.start => StartPage(farm: farm),
    _Place.fields => FieldsPage(farm: farm),
    _Place.barn => HerdPlanPage(farm: farm),
    _Place.stock => WarehousePage(farm: farm),
    _Place.journal => JournalPage(farm: farm),
    _Place.map => MapPage(farm: farm),
    _Place.more => MorePage(
      farm: farm,
      sync: _sync,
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
      if (_place == _Place.stock && !farm.seesMoney) {
        _place = _Place.start;
      }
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
      // the map and the journal are parts of a place of the menu
      final chosen = switch (_place) {
        _Place.map => _Place.fields,
        _Place.journal => _Place.more,
        final p => p,
      };
      final places = [
        for (final p in _menu)
          if (farm.seesMoney || p != _Place.stock) p,
      ];
      final Widget scaffold;
      if (wide) {
        scaffold = Scaffold(
          body: Row(
            children: [
              SizedBox(
                width: 210,
                child: TourMark(
                  'nav',
                  child: ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(6, 4, 0, 14),
                        child: Text(
                          'Miedza',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      for (final p in places)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _entry(p, chosen, side: true),
                        ),
                    ],
                  ),
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ],
          ),
          floatingActionButton: add,
        );
      } else {
        scaffold = Scaffold(
          body: body,
          floatingActionButton: add,
          bottomNavigationBar: SafeArea(
            child: TourMark(
              'nav',
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                decoration: BoxDecoration(
                  color: colors.surfaceContainer,
                  border: Border(
                    top: BorderSide(color: colors.outlineVariant, width: 2),
                  ),
                ),
                child: Row(
                  children: [
                    for (final p in places)
                      Expanded(child: _entry(p, chosen, side: false)),
                  ],
                ),
              ),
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

/// The app with its menu over a made-up farm, opened at [place].
Widget exampleHome(Farm farm, String place) => _Shell(
  farm: farm,
  checkUpdates: false,
  open: switch (place) {
    'fields' => _Place.fields,
    'barn' => _Place.barn,
    'stock' => _Place.stock,
    _ => _Place.start,
  },
);

/// The places of the app.
enum _Place { start, fields, barn, stock, journal, map, more }
