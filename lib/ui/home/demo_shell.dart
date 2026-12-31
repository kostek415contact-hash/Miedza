import 'package:material_ui/material_ui.dart';

import '../../data/core/demo.dart';
import '../../data/core/farm.dart';
import '../../l10n/strings.dart';
import '../guide/tour.dart';
import '../guide/tour_screens.dart';

/// Tells the guide buttons that they are over made-up records already.
class InDemo extends InheritedWidget {
  const InDemo({super.key, required this.farm, required super.child});

  final Farm farm;

  @override
  bool updateShouldNotify(InDemo old) => false;
}

/// The guide over a made-up farm: it has its own navigator for the screens
/// gone through, and leaves for the user's own records when the guide ends.
class DemoShell extends StatefulWidget {
  const DemoShell({super.key, required this.tour});

  /// The screen the guide starts on.
  final String tour;

  @override
  State<DemoShell> createState() => _DemoShellState();
}

class _DemoShellState extends State<DemoShell> {
  late final _farm = demoFarm();
  final _inner = GlobalKey<NavigatorState>();
  late final _first = MaterialPageRoute<void>(
    builder: (_) {
      final page = tourHome[widget.tour] ?? tourScreens[widget.tour]!;
      return ListenableBuilder(
        listenable: _farm,
        builder: (_, _) => page(_farm),
      );
    },
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _guide());
  }

  Future<void> _guide() async {
    // after the screen has slid in
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    await runTour(_first, _farm, widget.tour);
    if (mounted) _leave();
  }

  /// Closes the example, whatever was opened inside it.
  void _leave() {
    final own = ModalRoute.of(context)!;
    final navigator = Navigator.of(context);
    if (!own.isActive) return;
    navigator.popUntil((r) => r == own);
    navigator.pop();
  }

  @override
  void dispose() {
    _farm.store.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Material(
          color: colors.tertiaryContainer,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      t('demo.banner'),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: colors.onTertiaryContainer,
                      ),
                    ),
                  ),
                  TextButton(onPressed: _leave, child: Text(t('demo.close'))),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: InDemo(
              farm: _farm,
              child: NavigatorPopHandler(
                onPopWithResult: (_) => _inner.currentState!.maybePop(),
                child: Navigator(key: _inner, onGenerateRoute: (_) => _first),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
