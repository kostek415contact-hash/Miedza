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

  bool _newer(String wanted, String have) {
    List<int> parts(String v) => [
      for (final x in v.split('.')) int.tryParse(x) ?? 0,
    ];
    final a = parts(wanted), b = parts(have);
    for (var i = 0; i < a.length && i < b.length; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  Future<void> _ask(String question, String action, String name) async {
    if (await sure(context, question, action)) await act(name);
  }

  /// Only a restore and a new PocketBase can be taken back.
  bool _canUndo(List<Map> history) {
    for (final h in history.reversed) {
      if (h['ok'] == true &&
          const ['restore', 'pocketbase', 'undo'].contains(h['name'])) {
        return h['name'] != 'undo';
      }
    }
    return false;
  }

  Widget _history(Map<String, Object?> s) {
    final history = [
      for (final h in s['history'] as List? ?? const []) h as Map,
    ];
    return Panel(
      title: t('ver.history'),
      children: [
        if (history.isEmpty) hint(context, t('ver.history.none')),
        for (final h in history.reversed.take(8))
          line(
            '${timeText(h['time'] as num)} · ${t('op.${h['name']}')}',
            t(h['ok'] == true ? 'op.ok' : 'op.failed'),
          ),
        if (_canUndo(history))
          OutlinedButton(
            onPressed: busy
                ? null
                : () => _ask(t('ver.undo.question'), t('ver.undo'), 'undo'),
            child: Text(t('ver.undo')),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    final full = s?['history'] != null;
    final wanted = '${s?['pocketbaseWanted'] ?? ''}';
    final newer = full && _newer(wanted, '${s?['pocketbase']}');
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('update.at_start')),
                value: sync.farm.autoUpdate,
                onChanged: (v) => setState(() => sync.farm.setAutoUpdate(v)),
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
                if (newer)
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () => _ask(
                            t('ver.pocketbase.question', {'version': wanted}),
                            t('ver.pocketbase', {'version': wanted}),
                            'pocketbase',
                          ),
                    child: Text(t('ver.pocketbase', {'version': wanted})),
                  ),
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
                if (full)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(t('ver.nightly')),
                    subtitle: Text(t('ver.nightly.about')),
                    value: s['nightly'] == true,
                    onChanged: busy
                        ? null
                        : (v) => act('nightly', value: v ? 'on' : 'off'),
                  )
                else
                  Text(t('ver.old_panel')),
              ],
            ),
          ] else if (available && s != null)
            Panel(children: [Text(t('srv.no_panel'))]),
          if (busy) ...[const LinearProgressIndicator(), gap],
          if (message != null) Text(message!),
        ],
        [if (panel && widget.wide) backupsPanel(s!)],
        [if (panel && full) _history(s!)],
      ],
    );
  }
}
