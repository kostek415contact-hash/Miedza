import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../l10n/strings.dart';
import 'fields_page.dart';
import 'history_page.dart';
import 'info_pages.dart';
import 'theme.dart';

class MiedzaApp extends StatelessWidget {
  const MiedzaApp({super.key, required this.farm});

  final Farm farm;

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
      home: _Shell(farm: farm),
    ),
  );
}

class _Shell extends StatefulWidget {
  const _Shell({required this.farm});

  final Farm farm;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int _index = 0;

  static const _icons = [
    Icons.grass,
    Icons.history,
    Icons.gavel,
    Icons.palette,
  ];
  static const _labels = [
    'nav.fields',
    'nav.history',
    'nav.norms',
    'nav.settings',
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.farm,
    builder: (context, _) {
      final farm = widget.farm;
      final page = [
        FieldsPage(farm: farm),
        HistoryPage(farm: farm),
        const NormsPage(),
        SettingsPage(farm: farm),
      ][_index];
      void select(int i) => setState(() => _index = i);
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
              Expanded(child: page),
            ],
          ),
        );
      }
      return Scaffold(
        body: page,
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
