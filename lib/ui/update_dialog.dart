import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/updater.dart';
import '../l10n/strings.dart';
import 'widgets.dart';

/// At start errors (for example no internet) are ignored silently.
Future<void> checkForUpdate(
  BuildContext context,
  Farm farm, {
  bool manual = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));
  var accepted = manual;
  try {
    final update = await findUpdate();
    if (!context.mounted) return;
    if (update == null) {
      if (manual) say(t('update.none'));
      return;
    }
    final changes = await findChanges(update);
    if (!context.mounted) return;
    if (!await confirm(
      context,
      t('update.title', {'version': update.version}),
      [
        if (changes.isNotEmpty) '${t('update.changes')}\n\n$changes',
        t('update.question'),
      ].join('\n\n'),
      t('update.install'),
    )) {
      return;
    }
    accepted = true;
    farm.store.backup();
    if (!context.mounted) return;
    final progress = ValueNotifier(const Progress('update.connecting'));
    final navigator = Navigator.of(context, rootNavigator: true);
    final window = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ProgressDialog(update.version, progress),
    );
    navigator.push(window);
    try {
      await installUpdate(update, (p) => progress.value = p);
    } finally {
      if (window.isActive) navigator.removeRoute(window);
    }
  } catch (e) {
    if (!accepted) return;
    final reason = e is UpdateException ? t(e.key, e.args) : '$e';
    say(t('update.failed', {'error': reason}));
  }
}

class _ProgressDialog extends StatelessWidget {
  const _ProgressDialog(this.version, this.progress);

  final String version;
  final ValueNotifier<Progress> progress;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: AlertDialog(
      title: Text(t('update.title', {'version': version})),
      content: ValueListenableBuilder(
        valueListenable: progress,
        builder: (context, step, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t(step.key, step.args)),
            gap,
            LinearProgressIndicator(value: step.done),
          ],
        ),
      ),
    ),
  );
}
