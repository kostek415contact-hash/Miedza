import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import 'kit.dart';
import 'mock.dart';
import 'widgets.dart';

/// "Gdzie co jest": six short cards about the whole app.
class GuidePage extends StatefulWidget {
  const GuidePage({super.key});

  static const steps = 6;

  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> {
  var _at = 0;

  @override
  Widget build(BuildContext context) {
    final n = _at + 1;
    final items = t('guide.$n.items').split('|');
    final last = n == GuidePage.steps;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('guide.$n.title')),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            spacing: 10,
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () =>
                      _at == 0 ? Navigator.pop(context) : setState(() => _at--),
                  child: Text(t(_at == 0 ? 'guide.skip' : 'nav.back')),
                ),
              ),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: () =>
                      last ? Navigator.pop(context) : setState(() => _at++),
                  child: Text(t(last ? 'guide.start' : 'tour.next')),
                ),
              ),
            ],
          ),
        ),
      ),
      body: PageBody(
        children: [
          StepBar(current: _at, count: GuidePage.steps),
          Text(t('guide.$n.text'), style: const TextStyle(fontSize: 17)),
          gap,
          for (var i = 0; i + 1 < items.length; i += 2)
            InfoCard(title: items[i], sub: items[i + 1]),
          InfoCard(
            title: t('guide.where'),
            sub: t('guide.$n.where'),
            warn: true,
          ),
        ],
      ),
    );
  }
}
