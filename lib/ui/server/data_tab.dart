import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/sync/sync.dart';
import '../../data/sync/sync_status.dart';
import '../../l10n/strings.dart';
import '../settings/changes_page.dart';
import '../settings/role_names.dart';
import '../common/widgets.dart';
import 'pairing_page.dart';
import 'server_common.dart';

/// Whether the data is in step, the account, its devices and what clashed.
class DataTab extends StatefulWidget {
  const DataTab({
    super.key,
    required this.status,
    required this.login,
    this.wide = false,
  });

  final bool wide;

  final SyncStatus status;

  /// The fields to sign in with, owned by the page.
  final List<Widget> Function() login;

  @override
  State<DataTab> createState() => _DataTabState();
}

class _DataTabState extends State<DataTab> {
  List<SyncDevice> _devices = [];

  Sync get sync => widget.status.sync;

  @override
  void initState() {
    super.initState();
    unawaited(_loadDevices());
  }

  Future<void> _loadDevices() async {
    if (!sync.loggedIn) return;
    try {
      final list = await sync.devices();
      if (mounted) setState(() => _devices = list);
    } catch (_) {
      // without the server the list is left out
    }
  }

  void _open(Widget page) =>
      Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => page),
      ).then((_) {
        if (mounted) setState(() {});
      });

  Future<void> _away() async {
    final input = TextEditingController(text: sync.away);
    final typed = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(t('data.away')),
        content: Column(
          children: [
            Text(t('data.away.about')),
            TextField(
              controller: input,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: t('sync.server')),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('action.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, input.text),
            child: Text(t('action.save')),
          ),
        ],
      ),
    );
    if (typed == null || !mounted) return;
    try {
      setState(() => sync.setAway(typed));
    } on FormatException catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t(e.message))));
    }
  }

  String _when(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return t('sync.never');
    return '${formatDate(d)}, ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.status;
    final message = status.message;
    final waiting = sync.loggedIn ? sync.farm.store.unsent().length : 0;
    final conflicts = sync.farm.store.conflicts().length;
    final history = OutlinedButton(
      onPressed: () => _open(ChangesPage(farm: sync.farm)),
      child: Text(t('changes.open')),
    );
    if (!sync.loggedIn) {
      return PageBody(
        children: [
          ...widget.login(),
          if (status.busy) ...[const LinearProgressIndicator(), gap],
          if (message != null) ...[Text(t(message.key, message.args)), gap],
          history,
        ],
      );
    }
    return Columns(
      wide: widget.wide,
      columns: [
        [
          Panel(
            good: true,
            title: t(
              status.busy
                  ? 'data.working'
                  : sync.lastSync.isEmpty || waiting > 0
                  ? 'data.pending'
                  : 'data.synced',
            ),
            children: [
              hint(
                context,
                '${_when(sync.lastSync)} · '
                '${t('data.waiting', {'count': waiting})}',
              ),
              if (message != null) Text(t(message.key, message.args)),
              if (status.busy) const LinearProgressIndicator(),
              FilledButton(
                onPressed: status.busy ? null : status.now,
                child: Text(t('sync.now')),
              ),
            ],
          ),
          Panel(
            title: sync.email,
            children: [
              hint(context, sync.server),
              if (!sync.isOwner)
                Text(
                  ['viewer', 'blocked'].contains(sync.role)
                      ? t('role.about.${sync.role}')
                      : t('role.about.custom', {'role': roleName(sync.role)}),
                ),
              hint(context, t('data.live')),
              OutlinedButton(
                onPressed: _away,
                child: Text(
                  sync.away.isEmpty
                      ? t('data.away')
                      : t('data.away.set', {'address': sync.away}),
                ),
              ),
              if (sync.away.isNotEmpty) ...[
                if (sync.onTheWay) hint(context, t('data.away.now')),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t('data.photos_home')),
                  value: sync.photosAtHome,
                  onChanged: (v) => setState(() => sync.photosAtHome = v),
                ),
              ],
            ],
          ),
        ],
        [
          Panel(
            title: t('security.devices'),
            children: [
              if (_devices.isEmpty) hint(context, t('security.devices_none')),
              for (final d in _devices)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        [
                          d.current ? '${d.name} (${t('data.this')})' : d.name,
                          if (d.version.isNotEmpty) d.version,
                        ].join(' · '),
                      ),
                    ),
                    hint(context, _when(d.seen)),
                  ],
                ),
              OutlinedButton(
                onPressed: () => _open(PairingPage(sync: sync)),
                child: Text(t('data.add_device')),
              ),
            ],
          ),
        ],
        [
          if (conflicts > 0)
            Panel(
              warn: true,
              title: t('data.conflicts', {'count': conflicts}),
              children: [
                OutlinedButton(
                  onPressed: () => _open(ChangesPage(farm: sync.farm)),
                  child: Text(t('data.check')),
                ),
              ],
            ),
          history,
          gap,
          OutlinedButton(
            onPressed: status.busy ? null : status.logout,
            child: Text(t('data.logout')),
          ),
        ],
      ],
    );
  }
}
