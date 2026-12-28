import 'dart:async';

import 'package:flutter/foundation.dart';

import 'server_api.dart';
import 'sync.dart';

/// Runs the exchange and remembers how the last one went. After [start] it also
/// runs by itself: after changes and every minute.
class SyncStatus extends ChangeNotifier {
  SyncStatus(this.sync, {required this.idle});

  final Sync sync;

  /// False while a form is open, so that nothing changes under the user.
  final bool Function() idle;

  bool busy = false;

  /// Translation key and placeholders of the last problem or result.
  ({String key, Map<String, Object> args})? message;

  Timer? _periodic, _debounce;

  void start() {
    sync.farm.addListener(_changed);
    _periodic = Timer.periodic(const Duration(minutes: 1), (_) => auto());
    auto();
  }

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), auto);
  }

  /// By itself: only when logged in and nothing is being edited.
  Future<void> auto() async {
    if (sync.loggedIn && idle()) await now();
  }

  Future<void> now() async {
    if (busy) return;
    await _attempt(() async {
      final r = await sync.run();
      if (r == null) return null;
      return r.conflicts > 0
          ? (key: 'sync.conflicts', args: {'count': r.conflicts})
          : null;
    });
  }

  Future<void> login(String address, String email, String password) async {
    await _attempt(() async {
      await sync.login(address, email, password);
      return null;
    });
    if (sync.loggedIn) await now();
  }

  Future<void> createAccount(
    String address,
    String email,
    String password,
  ) async {
    await _attempt(() async {
      await sync.createAccount(address, email, password);
      return null;
    });
    // the same answers mean something else here than at a login
    if (!sync.loggedIn && message?.key == 'sync.error.rejected') {
      message = (key: 'sync.error.create', args: const {});
      notifyListeners();
    }
    if (sync.loggedIn) await now();
  }

  void logout() {
    sync.logout();
    message = null;
    notifyListeners();
  }

  Future<void> _attempt(
    Future<({String key, Map<String, Object> args})?> Function() action,
  ) async {
    busy = true;
    notifyListeners();
    try {
      final result = await action();
      // a note about a conflict stays until the next exchange by hand
      if (result != null || message?.key != 'sync.conflicts') message = result;
    } on FormatException catch (e) {
      message = (
        key: e.message.startsWith('sync.') ? e.message : 'sync.error.answer',
        args: const {},
      );
    } on ServerException catch (e) {
      message = switch (e.status) {
        400 || 403 => (key: 'sync.error.rejected', args: const {}),
        401 => (key: 'sync.error.session', args: const {}),
        _ => (key: 'sync.error.server', args: {'status': e.status}),
      };
    } catch (e) {
      message = (key: 'sync.error.connection', args: {'error': e});
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    sync.farm.removeListener(_changed);
    _periodic?.cancel();
    _debounce?.cancel();
    super.dispose();
  }
}
