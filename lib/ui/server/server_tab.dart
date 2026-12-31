import 'package:material_ui/material_ui.dart';

import '../../data/sync/sync.dart';
import '../../l10n/strings.dart';
import '../settings/security_page.dart';
import '../common/widgets.dart';
import 'new_server_page.dart';
import 'server_common.dart';
import 'server_state.dart';

/// The server itself: does it run, how full it is, its copies and its log.
class ServerTab extends StatefulWidget {
  const ServerTab({super.key, required this.sync, this.wide = false});

  final Sync sync;

  /// On a wide screen the copies are shown with the versions.
  final bool wide;

  @override
  State<ServerTab> createState() => _ServerTabState();
}

class _ServerTabState extends State<ServerTab> with ServerState {
  @override
  Sync get sync => widget.sync;

  void _log(List<Object?> lines) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.8,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SelectableText(
          lines.join('\n'),
          style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
        ),
      ),
    ),
  );

  List<Widget> _state(Map<String, Object?> s) {
    num n(String key) => s[key] as num? ?? 0;
    final days = DateTime.now()
        .difference(
          DateTime.fromMillisecondsSinceEpoch(n('since').toInt() * 1000),
        )
        .inDays;
    void open(Widget page) =>
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    return [
      Panel(
        good: true,
        title: t('srv.works'),
        trailing: hint(
          context,
          days > 0
              ? t('srv.for_days', {'days': days})
              : t('srv.running', {'time': timeText(n('since'))}),
        ),
        children: [
          hint(context, '${sync.server} · PocketBase ${s['pocketbase']}'),
        ],
      ),
      Panel(
        children: [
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
          hint(context, t('srv.as_of', {'time': timeText(n('at'))})),
        ],
      ),
      if (!widget.wide) backupsPanel(s),
      Panel(
        title: t('srv.accounts.title'),
        children: [
          line(sync.email, t('srv.owner')),
          OutlinedButton(
            onPressed: () => open(SecurityPage(sync: sync)),
            child: Text(t('srv.accounts')),
          ),
        ],
      ),
      side([
        OutlinedButton(
          onPressed: () => _log(s['log'] as List? ?? const []),
          child: Text(t('srv.log')),
        ),
        OutlinedButton(
          onPressed: busy ? null : () => act('restart'),
          child: Text(t('srv.restart')),
        ),
      ]),
      gap,
    ];
  }

  @override
  Widget build(BuildContext context) {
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
        ],
        // the wide layout has it in the menu
        if (!widget.wide)
          OutlinedButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => NewServerPage(sync: sync),
              ),
            ),
            child: Text(t('new.open')),
          ),
      ],
    );
  }
}
