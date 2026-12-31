import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../data/farm.dart';
import '../data/sample.dart';
import '../data/fertiliser_register.dart';
import '../data/notifier.dart';
import '../data/register_asset.dart';
import '../data/register_update.dart';
import '../data/sync_status.dart';
import '../data/updater.dart';
import '../l10n/strings.dart';
import '../version.dart';
import 'notify_page.dart';
import 'records_page.dart';
import 'stage.dart';
import 'sync_page.dart';
import 'theme.dart';
import 'update_dialog.dart';
import 'widgets.dart';
import 'wipe_page.dart';

class NormsPage extends StatelessWidget {
  const NormsPage({super.key});

  // Titles of legal acts are quoted as published, so they stay in Polish.
  static const _acts = {
    'norms.sprays': 'Rozp. (WE) 1107/2009 art. 67\nRozp. (UE) 2023/564 i 2025/2203\nUstawa o środkach ochrony roślin',
    'norms.nitrates': 'Program azotanowy, Dz.U. 2023 poz. 244',
    'norms.schemes': 'Rozp. MRiRW, Dz.U. 2023 poz. 493 ze zm.',
    'norms.animals':
        'Ustawa o identyfikacji i rejestracji zwierząt, Dz.U. 2026 poz. 591',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t('norms.title')),
    ),
    bottomNavigationBar: Navigator.canPop(context) ? const FormFooter() : null,
    body: PageBody(
      children: [
        for (final e in _acts.entries)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Text(
                    t(e.key),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(t('${e.key}.plain')),
                  Text(e.value, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ),
        Text(t('norms.checked')),
        if (register.date != null)
          Text(t('norms.register', {'date': formatDate(register.date!)})),
      ],
    ),
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.farm, required this.sync});

  final Farm farm;
  final SyncStatus sync;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t('settings.title')),
    ),
    bottomNavigationBar: Navigator.canPop(context) ? const FormFooter() : null,
    body: PageBody(
      children: [
        Card(
          child: SwitchListTile(
            title: Text(t('settings.big_text')),
            subtitle: Text(t('settings.big_text.why')),
            value: farm.bigText,
            onChanged: farm.setBigText,
          ),
        ),
        Card(
          child: SwitchListTile(
            title: Text(t('settings.motion')),
            subtitle: Text(t('settings.motion.why')),
            value: farm.motion,
            onChanged: farm.setMotion,
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final e in themes.entries)
              ChoiceChip(
                avatar: CircleAvatar(
                  backgroundColor: e.value.colorScheme.primary,
                ),
                label: Text(t('theme.${e.key}')),
                selected: farm.theme == e.key,
                onSelected: (_) => farm.setTheme(e.key),
              ),
          ],
        ),
        gap,
        OutlinedButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const NormsPage()),
          ),
          child: Text(t('norms.title')),
        ),
        gap,
        OutlinedButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => NotifyPage(
                farm: farm,
                sink: PhoneNotifications.supported
                    ? PhoneNotifications()
                    : null,
              ),
            ),
          ),
          child: Text(t('notify.title')),
        ),
        gap,
        OutlinedButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => SyncPage(status: sync)),
          ),
          child: Text(t('sync.title')),
        ),
        gap,
        const RegisterButton(),
        gap,
        _FertiliserButton(farm: farm),
        gap,
        OutlinedButton(
          onPressed: () => makeBackup(context, farm),
          child: Text(t('backup.make')),
        ),
        gap,
        OutlinedButton(
          onPressed: () => checkBackup(context, farm, fromFile: false),
          child: Text(t('backup.try_now')),
        ),
        gap,
        OutlinedButton(
          onPressed: () => checkBackup(context, farm, fromFile: true),
          child: Text(t('backup.try_file')),
        ),
        gap,
        if (farm.mayLoadSample)
          OutlinedButton(
            onPressed: farm.loadSample,
            child: Text(t('sample.load')),
          ),
        if (farm.hasSample && farm.isOwner)
          OutlinedButton(
            onPressed: farm.removeSample,
            child: Text(t('sample.remove')),
          ),
        if (farm.mayLoadSample || farm.hasSample) Text(t('sample.note')),
        gap,
        if (farm.isOwner)
          OutlinedButton(
            onPressed: () => restoreBackup(context, farm),
            child: Text(t('backup.restore')),
          ),
        gap,
        SwitchListTile(
          title: Text(t('update.at_start')),
          value: farm.autoUpdate,
          onChanged: farm.setAutoUpdate,
        ),
        OutlinedButton(
          onPressed: () => checkForUpdate(context, farm, manual: true),
          child: Text(t('update.check')),
        ),
        gap,
        if (farm.isOwner)
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
              side: BorderSide(
                color: Theme.of(context).colorScheme.error,
                width: 2,
              ),
            ),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => WipePage(status: sync)),
            ),
            child: Text(t('wipe.title')),
          ),
        gap,
        Text(t('settings.version', {'version': appVersion})),
      ],
    ),
  );
}

/// Shows the date of the product database and refreshes it from gov.pl.
class RegisterButton extends StatefulWidget {
  const RegisterButton({super.key});

  @override
  State<RegisterButton> createState() => _RegisterButtonState();
}

class _RegisterButtonState extends State<RegisterButton> {
  Progress? _progress;

  Future<void> _refresh() async {
    final messenger = ScaffoldMessenger.of(context);
    void show(Progress p) {
      if (mounted) setState(() => _progress = p);
    }

    String message;
    try {
      show(const Progress('update.connecting'));
      final dir = await getApplicationSupportDirectory();
      final fresh = await updateRegister(dir.path, show);
      message = t('register.done', {'date': formatDate(fresh.date!)});
    } on FormatException {
      message = t('register.changed');
    } on UpdateException catch (e) {
      message = t('register.failed', {'error': t(e.key, e.args)});
    } catch (e) {
      message = t('register.failed', {'error': e});
    }
    if (mounted) setState(() => _progress = null);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    final date = register.date;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (date != null) Text(t('register.date', {'date': formatDate(date)})),
        gap,
        OutlinedButton(
          onPressed: progress == null ? _refresh : null,
          child: Text(t('register.refresh')),
        ),
        if (progress != null) ...[
          gap,
          LinearProgressIndicator(value: progress.done),
          Text(t(progress.key, progress.args)),
        ],
      ],
    );
  }
}

/// Fetches the names of the ministry's list of fertilisers.
class _FertiliserButton extends StatefulWidget {
  const _FertiliserButton({required this.farm});

  final Farm farm;

  @override
  State<_FertiliserButton> createState() => _FertiliserButtonState();
}

class _FertiliserButtonState extends State<_FertiliserButton> {
  var _busy = false;

  Future<void> _fetch() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    String message;
    try {
      final names = await downloadFertilisers();
      widget.farm.saveFertiliserRegister(names);
      message = t('fert.register_done', {'count': names.length});
    } on FormatException {
      message = t('register.changed');
    } on UpdateException catch (e) {
      message = t('fert.register_error', {'error': t(e.key, e.args)});
    } catch (e) {
      message = t('fert.register_error', {'error': e});
    }
    if (mounted) setState(() => _busy = false);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: _busy ? null : _fetch,
    child: Text(t(_busy ? 'update.connecting' : 'fert.register')),
  );
}
