import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../l10n/strings.dart';
import 'stage.dart';
import 'widgets.dart';

/// Raised when the terms change in substance, so that they are shown again.
const termsVersion = '1';

const _terms = ['use', 'duty', 'advice', 'ai', 'data', 'sources', 'liability'];
const _privacy = ['where', 'what', 'out', 'people', 'rights'];

/// The terms of use, or the privacy notice.
class TermsPage extends StatelessWidget {
  const TermsPage({super.key, this.privacy = false});

  final bool privacy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final group = privacy ? 'privacy' : 'terms';
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('$group.title')),
      ),
      body: PageBody(
        children: [
          for (final key in privacy ? _privacy : _terms) ...[
            Text(t('$group.$key.title'), style: theme.textTheme.titleMedium),
            Text(t('$group.$key')),
            gap,
          ],
        ],
      ),
    );
  }
}

/// The keys of every text shown, for the test which looks for them all.
Iterable<String> termsKeys() => [
  for (final k in _terms) ...['terms.$k', 'terms.$k.title'],
  for (final k in _privacy) ...['privacy.$k', 'privacy.$k.title'],
];

/// Asks once on every device, and again after the terms change.
Future<void> askForTerms(BuildContext context, Farm farm) async {
  if (farm.store.local('terms') == termsVersion) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(t('terms.ask.title')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t('terms.ask')),
              for (final privacy in [false, true])
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => TermsPage(privacy: privacy),
                    ),
                  ),
                  child: Text(t(privacy ? 'privacy.title' : 'terms.title')),
                ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () {
              farm.store.setLocal('terms', termsVersion);
              Navigator.pop(context);
            },
            child: Text(t('terms.accept')),
          ),
        ],
      ),
    ),
  );
}
