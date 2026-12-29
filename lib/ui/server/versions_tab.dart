import 'package:material_ui/material_ui.dart';

import '../../data/sync.dart';
import '../../l10n/strings.dart';
import '../../version.dart';
import '../update_dialog.dart';
import '../widgets.dart';
import 'server_common.dart';
import 'server_state.dart';

/// Updates of the app, of the server's files and of its system.
class VersionsTab extends StatefulWidget {
  const VersionsTab({super.key, required this.sync, this.wide = false});

  final Sync sync;
  final bool wide;

  @override
  State<VersionsTab> createState() => _VersionsTabState();
}

class _VersionsTabState extends State<VersionsTab> with ServerState {
  @override
  Sync get sync => widget.sync;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final panel = available && s?['panel'] == true;
    final packages = (s?['packages'] as num? ?? 0).toInt();
    return Columns(
      wide: widget.wide,
      columns: [
        [
          Panel(
            title: t('ver.app', {'version': appVersion}),
            children: [
              Text(t('ver.app.about')),
              FilledButton(
                onPressed: () =>
                    checkForUpdate(context, sync.farm, manual: true),
                child: Text(t('ver.check')),
              ),
            ],
          ),
          if (panel) ...[
            Panel(
              title: t('ver.server'),
              warn: packages > 0,
              children: [
                line(t('ver.files'), t('ver.files.auto')),
                line('PocketBase', '${s!['pocketbase']}'),
                line(
                  t('ver.system'),
                  packages > 0
                      ? t('ver.system.waiting', {'count': packages})
                      : t('ver.system.current'),
                ),
                if (packages > 0)
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () async {
                            if (await sure(
                              context,
                              t('ver.system.question'),
                              t('ver.system.update'),
                            )) {
                              await act('system');
                            }
                          },
                    child: Text(t('ver.system.update')),
                  ),
                OutlinedButton(
                  onPressed: busy ? null : () => act('update'),
                  child: Text(t('ver.server.now')),
                ),
                hint(context, t('ver.server.about')),
              ],
            ),
          ] else if (available && s != null)
            Panel(children: [Text(t('srv.no_panel'))]),
          if (busy) ...[const LinearProgressIndicator(), gap],
          if (message != null) Text(message!),
        ],
        [if (panel && widget.wide) backupsPanel(s!)],
        [
          if (panel && '${s!['last'] ?? ''}'.isNotEmpty)
            Panel(title: t('ver.last'), children: [Text('${s['last']}')]),
        ],
      ],
    );
  }
}
