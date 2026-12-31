import 'package:material_ui/material_ui.dart';

import '../data/demo.dart';
import '../data/farm.dart';
import '../l10n/strings.dart';
import 'kit.dart';

/// A real screen of the app over a made-up farm. It has its own navigator, so
/// that whatever is opened from it stays under the banner.
class DemoShell extends StatefulWidget {
  const DemoShell({super.key, required this.page, this.tour = ''});

  /// The guide to start on the screen.
  final String tour;

  final Widget Function(Farm demo) page;

  @override
  State<DemoShell> createState() => _DemoShellState();
}

class _DemoShellState extends State<DemoShell> {
  late final _farm = demoFarm();
  final _inner = GlobalKey<NavigatorState>();
  late final _request = TourRequest(_farm, widget.tour);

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
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(t('demo.close')),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            // the back gesture goes back inside first
            child: TourAuto(
              next: _request,
              child: NavigatorPopHandler(
                onPopWithResult: (_) => _inner.currentState!.maybePop(),
                child: Navigator(
                  key: _inner,
                  onGenerateRoute: (settings) => MaterialPageRoute<void>(
                    settings: settings,
                    builder: (_) => ListenableBuilder(
                      listenable: _farm,
                      builder: (_, _) => widget.page(_farm),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
