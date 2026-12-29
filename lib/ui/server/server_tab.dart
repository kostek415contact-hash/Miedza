import 'package:material_ui/material_ui.dart';

import '../../data/sync.dart';
import '../../l10n/strings.dart';
import '../security_page.dart';
import '../widgets.dart';
import 'new_server_page.dart';
import 'pairing_page.dart';
import 'server_common.dart';
import 'server_state.dart';

/// The server itself: does it run, how full it is, its copies and its log.
class ServerTab extends StatefulWidget {
  const ServerTab({super.key, required this.sync});

  final Sync sync;

  @override
  State<ServerTab> createState() => _ServerTabState();
}

class _ServerTabState extends State<ServerTab> with ServerState {
  @override
  Sync get sync => widget.sync;

  Future<void> _restore(String file) async {
    if (await sure(
      context,
      t('srv.restore.question', {'file': file}),
      t('srv.restore'),
    )) {
      await act('restore', file: file);
    }
  }

  List<Widget> _state(Map<String, Object?> s) {
    num n(String key) => s[key] as num? ?? 0;
    final backups = [
      for (final b in s['backups'] as List? ?? const []) b as Map,
    ];
    return [
      Panel(
        title: t('srv.running', {'time': timeText(n('since'))}),
        children: [
          Text('${sync.server} · PocketBase ${s['pocketbase']}'),
          line(t('srv.data'), sizeText(n('data') - n('files'))),
          line(t('srv.files'), sizeText(n('files'))),
          if (n('disk') > 0) ...[
            line(
              t('srv.disk'),
              t('srv.of', {
                'used': sizeText(n('disk') - n('diskFree')),
                'all': sizeText(n('disk')),
              }),
            ),
            LinearProgressIndicator(value: 1 - n('diskFree') / n('disk')),
          ],
          Text(t('srv.as_of', {'time': timeText(n('at'))})),
        ],
      ),
      Panel(
        title: t('srv.backups'),
        warn: backups.isEmpty,
        children: [
          Text(t(backups.isEmpty ? 'srv.no_backups' : 'srv.backups.about')),
          for (final b in backups.take(14))
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(timeText(b['time'] as num)),
              subtitle: Text('${b['file']} · ${sizeText(b['size'] as num)}'),
              trailing: TextButton(
                onPressed: busy ? null : () => _restore('${b['file']}'),
                child: Text(t('srv.restore')),
              ),
            ),
          FilledButton(
            onPressed: busy ? null : () => act('backup'),
            child: Text(t('srv.backup_now')),
          ),
        ],
      ),
      Panel(
        title: t('srv.log'),
        children: [
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(t('srv.log.show')),
            children: [
              SelectableText(
                (s['log'] as List? ?? const []).join('\n'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              ),
            ],
          ),
          OutlinedButton(
            onPressed: busy ? null : () => act('restart'),
            child: Text(t('srv.restart')),
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    void open(Widget page) =>
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    final s = state;
    return PageBody(
      children: [
        if (!available)
          Panel(
            children: [
              Text(t(sync.loggedIn ? 'srv.owner_only' : 'srv.sign_in')),
            ],
          )
        else if (s != null && s['panel'] == true)
          ..._state(s)
        else if (s != null)
          Panel(warn: true, children: [Text(t('srv.no_panel'))]),
        if (busy) ...[const LinearProgressIndicator(), gap],
        if (message != null) ...[Text(message!), gap],
        if (available) ...[
          OutlinedButton(
            onPressed: busy ? null : () => act('status'),
            child: Text(t('srv.refresh')),
          ),
          gap,
          OutlinedButton(
            onPressed: () => open(SecurityPage(sync: sync)),
            child: Text(t('srv.accounts')),
          ),
          gap,
          OutlinedButton.icon(
            icon: const Icon(Icons.qr_code),
            label: Text(t('pair.show')),
            onPressed: () => open(PairingPage(sync: sync)),
          ),
          gap,
        ],
        OutlinedButton.icon(
          icon: const Icon(Icons.add),
          label: Text(t('new.title')),
          onPressed: () => open(NewServerPage(sync: sync)),
        ),
      ],
    );
  }
}
