import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/server_api.dart';
import '../../data/sync.dart';
import '../../l10n/strings.dart';
import 'server_common.dart';

/// Reads the state of the server and passes requests to it; shared by the tabs
/// "Serwer" and "Wersje".
mixin ServerState<T extends StatefulWidget> on State<T> {
  Sync get sync;

  Map<String, Object?>? state;
  String? message;
  bool busy = false;

  bool get available => sync.loggedIn && sync.isOwner;

  @override
  void initState() {
    super.initState();
    if (available) unawaited(load());
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (!mounted) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await action();
    } on ServerException catch (e) {
      message = e.status == 404
          ? t('srv.no_panel')
          : t('sync.error.server', {'status': e.status});
    } on FormatException catch (e) {
      message = e.message.startsWith('sync.')
          ? t(e.message)
          : t('sync.error.answer');
    } catch (e) {
      message = t('sync.error.connection', {'error': e});
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> load() => _guard(() async {
    state = await sync.serverStatus();
  });

  /// Sends a request and reads the state again once the server has done it.
  Future<void> act(String name, {String? file}) => _guard(() async {
    final before = state?['at'];
    await sync.serverAction(name, file: file);
    for (var i = 0; i < 40 && mounted; i++) {
      await Future<void>.delayed(const Duration(seconds: 3));
      try {
        final now = await sync.serverStatus();
        if (now['at'] != before) {
          state = now;
          final last = '${now['last']}';
          if (last.contains('failed')) message = t('srv.failed');
          return;
        }
      } catch (_) {
        // the server is restarting
      }
    }
    message = t('srv.still_working');
  });

  Future<void> _restore(List<Map> backups) async {
    final file = await choose<String>(context, t('srv.restore.pick'), [
      for (final b in backups)
        (
          value: '${b['file']}',
          label: timeText(b['time'] as num),
          detail: '${b['file']} · ${sizeText(b['size'] as num)}',
        ),
    ]);
    if (file == null || !mounted) return;
    if (await sure(
      context,
      t('srv.restore.question', {'file': file}),
      t('srv.restore'),
    )) {
      await act('restore', file: file);
    }
  }

  Widget backupsPanel(Map<String, Object?> s) {
    final backups = [
      for (final b in s['backups'] as List? ?? const []) b as Map,
    ];
    return Panel(
      title: t('srv.backups'),
      warn: backups.isEmpty,
      children: [
        Text(t(backups.isEmpty ? 'srv.no_backups' : 'srv.backups.about')),
        for (final b in backups.take(3))
          line(timeText(b['time'] as num), sizeText(b['size'] as num)),
        side([
          FilledButton(
            onPressed: busy ? null : () => act('backup'),
            child: Text(t('srv.backup_now')),
          ),
          OutlinedButton(
            onPressed: busy || backups.isEmpty ? null : () => _restore(backups),
            child: Text(t('srv.restore.more')),
          ),
        ]),
      ],
    );
  }
}
