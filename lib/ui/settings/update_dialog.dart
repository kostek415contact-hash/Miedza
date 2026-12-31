import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/sync/updater.dart';
import '../../l10n/strings.dart';
import '../../version.dart';
import '../common/farm_icons.dart';
import '../common/stage.dart';
import '../common/widgets.dart';

/// At start errors (for example no internet) are ignored silently.
Future<void> checkForUpdate(
  BuildContext context,
  Farm farm, {
  bool manual = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final Update? update;
  final String changes;
  try {
    update = await findUpdate();
    if (!context.mounted) return;
    if (update == null) {
      if (manual) {
        messenger.showSnackBar(SnackBar(content: Text(t('update.none'))));
      }
      return;
    }
    changes = await findChanges(update);
  } catch (e) {
    if (manual) messenger.showSnackBar(SnackBar(content: Text(_failed(e))));
    return;
  }
  if (!context.mounted) return;
  final offer = UpdateOffer(version: update.version, changes: changes);
  // a sheet from the bottom on a phone, a window in the middle on a computer
  final wanted = MediaQuery.sizeOf(context).width < 700
      ? await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => offer,
        )
      : await showDialog<bool>(
          context: context,
          builder: (_) => Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: offer,
            ),
          ),
        );
  if (wanted == true && context.mounted) {
    await takeUpdate(context, farm, update);
  }
}

String _failed(Object e) => t('update.failed', {
  'error': e is UpdateException ? t(e.key, e.args) : '$e',
});

/// Keeps a copy of the data, then downloads and installs [update].
Future<void> takeUpdate(BuildContext context, Farm farm, Update update) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  try {
    farm.store.backup();
    final progress = ValueNotifier(const Progress('update.connecting'));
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
    messenger.showSnackBar(SnackBar(content: Text(_failed(e))));
  }
}

/// The new version with what it brings, to take now or later.
class UpdateOffer extends StatelessWidget {
  const UpdateOffer({super.key, required this.version, required this.changes});

  final String version, changes;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            child: _Details(
              title: t('update.title', {'version': version}),
              version: version,
              changes: changes,
            ),
          ),
        ),
        gap,
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(t('update.later')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(t('update.install')),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Icon, title, "from which to which" and the list of changes.
class _Details extends StatelessWidget {
  const _Details({required this.title, this.version, this.changes = ''});

  final String title, changes;
  final String? version;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const bold = TextStyle(fontWeight: FontWeight.w700);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.primary,
              borderRadius: BorderRadius.circular(18),
            ),
            child: FarmIcon('harvest', size: 44, color: colors.onPrimary),
          ),
        ),
        gap,
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        if (version != null) ...[
          const SizedBox(height: 8),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: colors.secondaryContainer,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(appVersion, style: bold),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(Icons.arrow_forward, size: 18),
                  ),
                  Text(version!, style: bold),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(t('update.backup_first'), textAlign: TextAlign.center),
        ],
        if (changes.isNotEmpty) ...[
          gap,
          Text(
            t('update.changes'),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          for (final line in changes.split('\n'))
            if (line.startsWith('• '))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.eco, size: 18, color: colors.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text(line.substring(2))),
                  ],
                ),
              )
            else if (line.trim().isNotEmpty && line.trim() != version)
              // the number of an earlier version that was skipped
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(line.trim()),
              ),
        ],
      ],
    );
  }
}

/// The app's own card among versions: what is waiting, and a way to check again.
class AppUpdateCard extends StatefulWidget {
  const AppUpdateCard({
    super.key,
    required this.farm,
    this.find = findUpdate,
    this.changesOf = findChanges,
  });

  final Farm farm;
  final Future<Update?> Function() find;
  final Future<String> Function(Update) changesOf;

  @override
  State<AppUpdateCard> createState() => _AppUpdateCardState();
}

class _AppUpdateCardState extends State<AppUpdateCard> {
  bool _checking = false, _checked = false;
  Update? _update;
  String _changes = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    // when the check at start is on, the card shows what waits by itself
    if (widget.farm.autoUpdate) _check(silent: true);
  }

  Future<void> _check({bool silent = false}) async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final update = await widget.find();
      final changes = update == null ? '' : await widget.changesOf(update);
      _update = update;
      _changes = changes;
      _checked = true;
    } catch (e) {
      if (!silent) _error = _failed(e);
    }
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final update = _update;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Details(
          title: update != null
              ? t('update.waiting', {'version': update.version})
              : _checked
              ? t('update.latest', {'version': appVersion})
              : t('ver.app', {'version': appVersion}),
          version: update?.version,
          changes: _changes,
        ),
        gap,
        if (_checking) const LinearProgressIndicator(),
        if (_error != null) Text(_error!, textAlign: TextAlign.center),
        if (update != null)
          FilledButton.icon(
            onPressed: () => takeUpdate(context, widget.farm, update),
            icon: const Icon(Icons.download),
            label: Text(t('update.take')),
          ),
        TextButton(
          onPressed: _checking ? null : () => _check(),
          child: Text(t(_checked ? 'update.again' : 'ver.check')),
        ),
      ],
    );
  }
}

/// The updates of the application, reached from "More".
class UpdatesPage extends StatelessWidget {
  const UpdatesPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('update.page')),
      ),
      bottomNavigationBar: const FormFooter(),
      body: PageBody(
        children: [
          AppUpdateCard(farm: farm),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t('update.at_start')),
            value: farm.autoUpdate,
            onChanged: farm.setAutoUpdate,
          ),
        ],
      ),
    ),
  );
}

/// Which of the stages of [updateStages] the step belongs to.
int updateStage(String key) => switch (key) {
  'update.checking_file' => 2,
  'update.installing' => 3,
  _ => 1,
};

const updateStages = [
  'update.stage.backup',
  'update.stage.download',
  'update.stage.check',
  'update.stage.install',
];

class _ProgressDialog extends StatelessWidget {
  const _ProgressDialog(this.version, this.progress);

  final String version;
  final ValueNotifier<Progress> progress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(t('update.progress', {'version': version})),
        content: ValueListenableBuilder(
          valueListenable: progress,
          builder: (context, step, _) {
            final now = updateStage(step.key);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, key) in updateStages.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          i < now
                              ? Icons.check_circle
                              : i == now
                              ? Icons.arrow_circle_right
                              : Icons.circle_outlined,
                          color: i <= now ? colors.primary : colors.outline,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            t(key),
                            style: i == now
                                ? const TextStyle(fontWeight: FontWeight.w800)
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                gap,
                if (step.args['got'] case final got?) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        t('update.mb', {'got': got}),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          step.args['total'] == null
                              ? ''
                              : t('update.mb_of', {
                                  'total': step.args['total']!,
                                }),
                        ),
                      ),
                      if (step.done case final done?)
                        Text(
                          '${(done * 100).floor()}%',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                LinearProgressIndicator(
                  value: step.done,
                  minHeight: 12,
                  borderRadius: BorderRadius.circular(99),
                ),
                const SizedBox(height: 6),
                // the numbers above say it all for a whole package
                if (!step.key.startsWith('update.downloading'))
                  Text(t(step.key, step.args)),
              ],
            );
          },
        ),
      ),
    );
  }
}
