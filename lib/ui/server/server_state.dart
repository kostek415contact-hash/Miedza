import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/server_api.dart';
import '../../data/sync.dart';
import '../../l10n/strings.dart';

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
}
