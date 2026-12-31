import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/ai/ai_engine.dart';
import '../../data/core/farm.dart';
import '../../data/core/sample.dart';
import '../../data/registers/fertiliser_register.dart';
import '../../data/device/notifier.dart';
import '../../data/registers/register_asset.dart';
import '../../data/registers/register_update.dart';
import '../../data/sync/sync_status.dart';
import '../../data/sync/updater.dart';
import '../../l10n/strings.dart';
import '../../version.dart';
import 'notify_page.dart';
import '../records/records_page.dart';
import '../common/stage.dart';
import 'sync_page.dart';
import '../common/theme.dart';
import 'update_dialog.dart';
import '../common/widgets.dart';
import 'wipe_page.dart';
import '../common/mock.dart';
import '../assistant/assistant_page.dart' show aiOn;
import '../office/law_page.dart';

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
      maxWidth: 1100,
      children: split(
        context,
        [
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
          _link(
            context,
            'norms.title',
            'settings.norms.sub',
            const NormsPage(),
          ),
          _link(
            context,
            'notify.title',
            'settings.notify.sub',
            NotifyPage(
              farm: farm,
              sink: PhoneNotifications.supported ? PhoneNotifications() : null,
            ),
          ),
          _link(
            context,
            'sync.title',
            'settings.sync.sub',
            SyncPage(status: sync),
          ),
        ],
        [
          Fold(
            title: t('settings.bases'),
            children: [
              const RegisterButton(),
              gap,
              _FertiliserButton(farm: farm),
            ],
          ),
          Fold(
            title: t('assistant.title'),
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('assistant.on')),
                subtitle: Text(t('assistant.on.hint')),
                value: aiOn(farm),
                onChanged: (v) {
                  if (!v) AiEngine.instance.stop();
                  farm.store.setLocal('ai', v ? '' : 'off');
                  farm.reload();
                },
              ),
            ],
          ),
          Fold(
            title: t('settings.backup'),
            children: [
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
              if (farm.isOwner) ...[
                gap,
                OutlinedButton(
                  onPressed: () => restoreBackup(context, farm),
                  child: Text(t('backup.restore')),
                ),
              ],
            ],
          ),
          Fold(
            title: t('update.page'),
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('update.at_start')),
                value: farm.autoUpdate,
                onChanged: farm.setAutoUpdate,
              ),
              OutlinedButton(
                onPressed: () => checkForUpdate(context, farm, manual: true),
                child: Text(t('update.check')),
              ),
            ],
          ),
          if (farm.mayLoadSample || farm.hasSample)
            Fold(
              // open on a new farm, where it is what one looks for
              open: farm.mayLoadSample,
              title: t('settings.sample'),
              children: [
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
                Text(t('sample.note')),
              ],
            ),
          if (farm.isOwner) ...[
            gap,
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
          ],
          gap,
          Text(t('settings.version', {'version': appVersion})),
        ],
      ),
    ),
  );

  Widget _link(BuildContext context, String title, String sub, Widget page) =>
      InfoCard(
        title: t(title),
        sub: t(sub),
        trailing: '›',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => page),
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
