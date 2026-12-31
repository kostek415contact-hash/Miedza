import 'package:material_ui/material_ui.dart';

import '../../data/device/device_security.dart';
import '../../data/core/farm.dart';
import '../../data/sync/server_api.dart';
import '../../data/sync/sync.dart';
import '../../l10n/strings.dart';
import '../common/widgets.dart';

/// Covers the app until the PIN or the fingerprint is given, when a PIN is set.
class LockGate extends StatefulWidget {
  const LockGate({
    super.key,
    required this.farm,
    required this.child,
    this.security = const DeviceSecurity(),
    this.after = const Duration(minutes: 1),
  });

  final Farm farm;
  final Widget child;
  final DeviceSecurity security;

  /// How long in the background before it locks again.
  final Duration after;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> {
  late bool _locked = _pin.isNotEmpty;
  DateTime? _hidden;
  late final AppLifecycleListener _lifecycle;

  String get _pin => widget.farm.store.local('pin');

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => _hidden ??= DateTime.now(),
      onShow: () {
        final since = _hidden;
        _hidden = null;
        if (since != null &&
            _pin.isNotEmpty &&
            DateTime.now().difference(since) >= widget.after) {
          setState(() => _locked = true);
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      // kept alive, so that an open form is still there after unlocking
      Offstage(offstage: _locked, child: widget.child),
      if (_locked)
        HeroControllerScope.none(
          child: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => _LockScreen(
                farm: widget.farm,
                security: widget.security,
                onOpen: () => setState(() => _locked = false),
              ),
            ),
          ),
        ),
    ],
  );
}

class _LockScreen extends StatefulWidget {
  const _LockScreen({
    required this.farm,
    required this.security,
    required this.onOpen,
  });

  final Farm farm;
  final DeviceSecurity security;
  final VoidCallback onOpen;

  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> {
  final _input = TextEditingController();
  String? _error;
  bool _forgot = false, _busy = false;

  bool get _fingerprint => widget.farm.store.local('fingerprint') == '1';

  @override
  void initState() {
    super.initState();
    if (_fingerprint) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _touch());
    }
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _touch() async {
    final ok = await widget.security.authenticate('Miedza', t('action.cancel'));
    if (ok && mounted) _open();
  }

  void _open() {
    widget.farm.store.setLocal('pin_failed', '');
    widget.farm.store.setLocal('pin_wait', '');
    widget.onOpen();
  }

  void _check() {
    final store = widget.farm.store;
    // stored, so that restarting the app does not give new tries
    final wait = DateTime.tryParse(store.local('pin_wait'));
    final left = wait?.difference(DateTime.now()).inSeconds ?? 0;
    if (left > 0) {
      setState(() => _error = t('lock.wait', {'seconds': left}));
      return;
    }
    if (pinMatches(_input.text, store.local('pin'))) return _open();
    final failed = (int.tryParse(store.local('pin_failed')) ?? 0) + 1;
    store.setLocal('pin_failed', '$failed');
    if (failed >= 5) {
      store.setLocal(
        'pin_wait',
        DateTime.now().add(const Duration(seconds: 30)).toIso8601String(),
      );
    }
    _input.clear();
    setState(() => _error = t('lock.wrong'));
  }

  /// The server password removes a forgotten PIN.
  Future<void> _byPassword() async {
    final sync = Sync(widget.farm, security: widget.security);
    setState(() => _busy = true);
    try {
      await sync.renew(_input.text);
      widget.farm.store.setLocal('pin', '');
      widget.farm.store.setLocal('fingerprint', '');
      if (mounted) _open();
    } on ServerException {
      if (mounted) setState(() => _error = t('sync.error.rejected'));
    } catch (e) {
      if (mounted) {
        setState(() => _error = t('sync.error.connection', {'error': e}));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: PageBody(
        children: [
          const SizedBox(height: 48),
          const Icon(Icons.lock_outline, size: 56),
          gap,
          Text(
            t(_forgot ? 'lock.password' : 'lock.title'),
            textAlign: TextAlign.center,
          ),
          gap,
          TextField(
            key: ValueKey(_forgot),
            controller: _input,
            autofocus: !_fingerprint,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            keyboardType: _forgot
                ? TextInputType.visiblePassword
                : TextInputType.number,
            textAlign: TextAlign.center,
            decoration: InputDecoration(errorText: _error, errorMaxLines: 3),
            onSubmitted: (_) => _forgot ? _byPassword() : _check(),
          ),
          gap,
          FilledButton(
            onPressed: _busy ? null : (_forgot ? _byPassword : _check),
            child: Text(t('lock.unlock')),
          ),
          if (_fingerprint && !_forgot)
            TextButton.icon(
              icon: const Icon(Icons.fingerprint),
              label: Text(t('lock.fingerprint')),
              onPressed: _touch,
            ),
          if (!_forgot)
            TextButton(
              onPressed: () {
                if (widget.farm.store.local('account').isEmpty) {
                  setState(() => _error = t('lock.forgot_none'));
                } else {
                  _input.clear();
                  setState(() {
                    _forgot = true;
                    _error = null;
                  });
                }
              },
              child: Text(t('lock.forgot')),
            ),
        ],
      ),
    ),
  );
}
