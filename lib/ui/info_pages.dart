import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../l10n/strings.dart';
import '../version.dart';
import 'records_page.dart';
import 'theme.dart';
import 'update_dialog.dart';
import 'widgets.dart';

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
    appBar: AppBar(title: Text(t('norms.title'))),
    body: PageBody(
      children: [
        for (final e in _acts.entries)
          Card(
            child: ListTile(title: Text(t(e.key)), subtitle: Text(e.value)),
          ),
        Text(t('norms.checked')),
      ],
    ),
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('settings.title'))),
    body: PageBody(
      children: [
        for (final e in themes.entries)
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: e.value.appBarTheme.backgroundColor,
                child: Icon(Icons.circle, color: e.value.colorScheme.primary),
              ),
              title: Text(t('theme.${e.key}')),
              trailing: farm.theme == e.key ? const Icon(Icons.check) : null,
              onTap: () => farm.setTheme(e.key),
            ),
          ),
        gap,
        OutlinedButton(
          onPressed: () => makeBackup(context, farm),
          child: Text(t('backup.make')),
        ),
        gap,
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
        Text(t('settings.version', {'version': appVersion})),
      ],
    ),
  );
}
