import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'live_updates.dart';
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

  Timer? _periodic, _debounce, _ticker, _remote;
  LiveUpdates? _live;
  var _started = false;

  /// A change that came while something was being edited.
  var _waiting = false;

  void start() {
    _started = true;
    sync.farm.addListener(_changed);
    _periodic = Timer.periodic(const Duration(minutes: 1), (_) => auto());
    _ticker = Timer.periodic(const Duration(seconds: 3), (_) {
      _connect();
      // goes in as soon as the form is closed
      if (_waiting && idle()) auto();
    });
    _connect();
    auto();
  }

  /// The lasting connection follows logging in and out.
  void _connect() {
    if (!_started) return;
    if (_live != null && _live!.server == sync.server && sync.loggedIn) return;
    _live?.stop();
    _live = null;
    if (!sync.loggedIn) return;
    _live = LiveUpdates(sync.server, () => sync.token, () {
      _remote?.cancel();
      _remote = Timer(const Duration(milliseconds: 700), auto);
    })..start();
  }

  /// An old connection is often dead after the app was in the background.
  void resume() {
    _live?.stop();
    _live = null;
    _connect();
    auto();
  }

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), auto);
  }

  /// Before the app goes to the background: do not wait for more changes.
  void flush() {
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel();
      auto();
    }
  }

  /// By itself: only when logged in and nothing is being edited.
  Future<void> auto() async {
    if (!sync.loggedIn) return;
    _waiting = !idle();
    if (!_waiting) await now();
  }

  Future<void> now() async {
    if (busy) {
      _waiting = true; // once more after this one
      return;
    }
    await _attempt(() async {
      final r = await sync.run();
      if (r == null) return null;
      if (r.refused > 0) {
        return (key: 'sync.refused', args: {'count': r.refused});
      }
      if (r.clockAhead) {
        return (key: 'sync.clock', args: const <String, Object>{});
      }
      if (r.photosFailed > 0 && r.conflicts == 0) {
        return (key: 'sync.photos_failed', args: {'count': r.photosFailed});
      }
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

  /// Signs in with the code another device shows, once that one agrees.
  Future<void> join(
    String address,
    String email,
    String secret, {
    bool Function()? wanted,
  }) async {
    await _attempt(() async {
      await sync.joinByCode(address, email, secret, wanted: wanted);
      return null;
    });
    // "not found" here means refused, used up or too old
    if (!sync.loggedIn && message != null) {
      message = (key: 'pair.failed', args: const {});
      notifyListeners();
    }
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
    _connect();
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
        404 => (key: 'sync.error.old_server', args: const {}),
        429 => (key: 'sync.error.too_many', args: const {}),
        _ => (key: 'sync.error.server', args: {'status': e.status}),
      };
    } on IOException catch (e) {
      message = (key: 'sync.error.connection', args: {'error': e});
    } on TimeoutException catch (e) {
      message = (key: 'sync.error.connection', args: {'error': e});
    } catch (e) {
      message = (key: 'sync.error.app', args: {'error': e});
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    sync.farm.removeListener(_changed);
    _live?.stop();
    _periodic?.cancel();
    _ticker?.cancel();
    _remote?.cancel();
    _debounce?.cancel();
    super.dispose();
  }
}
