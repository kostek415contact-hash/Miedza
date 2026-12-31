import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/device/device_security.dart';
import '../../data/sync/server_api.dart';
import '../../data/sync/sync.dart';
import '../../l10n/strings.dart';
import 'role_names.dart';
import 'roles_page.dart';
import '../common/widgets.dart';
import '../common/stage.dart';

/// The lock of the app, the password of the account and its devices.
class SecurityPage extends StatefulWidget {
  const SecurityPage({
    super.key,
    required this.sync,
    this.security = const DeviceSecurity(),
  });

  final Sync sync;
  final DeviceSecurity security;

  @override
  State<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<SecurityPage> {
  final _pin = TextEditingController(), _again = TextEditingController();
  final _old = TextEditingController(), _new = TextEditingController();
  String? _pinError, _message;
  bool _fingerprintPossible = false, _busy = false;
  List<SyncDevice> _devices = [];
  List<Account> _accounts = [];
  List<String> _custom = ['worker'];
  final _email = TextEditingController(), _first = TextEditingController();
  String _role = 'worker';
  String? _accountMessage;

  Sync get _sync => widget.sync;
  String _local(String key) => _sync.farm.store.local(key);
  void _set(String key, String value) => _sync.farm.store.setLocal(key, value);

  @override
  void initState() {
    super.initState();
    widget.security.hasBiometrics().then((v) {
      if (mounted) setState(() => _fingerprintPossible = v);
    });
    _loadDevices();
    _loadAccounts();
  }

  @override
  void dispose() {
    for (final c in [_pin, _again, _old, _new, _email, _first]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadDevices() async {
    if (!_sync.loggedIn) return;
    try {
      final list = await _sync.devices();
      if (mounted) setState(() => _devices = list);
    } catch (_) {
      // without a connection there is just no list
    }
  }

  Future<void> _loadAccounts() async {
    if (!_sync.loggedIn || !_sync.isOwner) return;
    try {
      final list = await _sync.accounts();
      final custom = (await _sync.grants()).keys.toList()..sort();
      if (mounted) {
        setState(() {
          _accounts = list;
          _custom = custom;
          if (!_assignable.contains(_role)) _role = 'viewer';
        });
      }
    } catch (_) {
      // without a connection there is just no list
    }
  }

  /// Roles an account can be given.
  List<String> get _assignable => [..._custom, 'viewer', 'owner'];

  Future<void> _onAccounts(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _accountMessage = null;
    });
    String? message;
    try {
      await action();
      await _loadAccounts();
    } on FormatException catch (e) {
      message = t(e.message);
    } on ServerException catch (e) {
      message = e.status == 400
          ? t('accounts.rejected')
          : t('sync.error.server', {'status': e.status});
    } catch (e) {
      message = t('sync.error.connection', {'error': e});
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _accountMessage = message;
      });
    }
  }

  List<Widget> _accountSection(TextStyle? title) => [
    const Divider(height: 32),
    Text(t('accounts.title'), style: title),
    Text(t('accounts.about')),
    gap,
    OutlinedButton.icon(
      icon: const Icon(Icons.badge_outlined),
      label: Text(t('roles.title')),
      onPressed: () async {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => RolesPage(sync: _sync)),
        );
        await _loadAccounts();
      },
    ),
    for (final a in _accounts)
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(a.email.isEmpty ? t('accounts.no_email') : a.email),
        subtitle: a.current ? Text(t('accounts.you')) : null,
        trailing: a.current
            ? Text(t('role.owner'))
            : DropdownButton<String>(
                value: a.role.isEmpty ? 'owner' : a.role,
                items: [
                  for (final r in {
                    ..._assignable,
                    'blocked',
                    a.role.isEmpty ? 'owner' : a.role,
                  })
                    DropdownMenuItem(value: r, child: Text(roleName(r))),
                ],
                onChanged: _busy
                    ? null
                    : (r) => _onAccounts(() => _sync.setRole(a.id, r!)),
              ),
      ),
    gap,
    TextField(
      controller: _email,
      keyboardType: TextInputType.emailAddress,
      autocorrect: false,
      decoration: InputDecoration(labelText: t('sync.email')),
    ),
    gap,
    _secret(_first, 'security.new_password'),
    DropdownButtonFormField<String>(
      key: ValueKey(_assignable.join('|')),
      initialValue: _role,
      decoration: InputDecoration(labelText: t('accounts.role')),
      items: [
        for (final r in _assignable)
          DropdownMenuItem(value: r, child: Text(roleName(r))),
      ],
      onChanged: (r) => _role = r!,
    ),
    gap,
    OutlinedButton(
      onPressed: _busy
          ? null
          : () => _onAccounts(() async {
              await _sync.addAccount(_email.text, _first.text, _role);
              _email.clear();
              _first.clear();
            }),
      child: Text(t('accounts.add')),
    ),
    if (_accountMessage != null) ...[gap, Text(_accountMessage!)],
  ];

  void _savePin() {
    if (!validPin(_pin.text) || _pin.text != _again.text) {
      setState(
        () => _pinError = t(
          validPin(_pin.text) ? 'security.pin_differs' : 'security.pin_bad',
        ),
      );
      return;
    }
    _set('pin', hashPin(_pin.text));
    _pin.clear();
    _again.clear();
    setState(() => _pinError = null);
  }

  Future<void> _changePassword() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    String message;
    try {
      await _sync.changePassword(_old.text, _new.text);
      _old.clear();
      _new.clear();
      message = t('security.password_changed');
    } on FormatException catch (e) {
      message = t(e.message);
    } on ServerException catch (e) {
      message = e.status == 400
          ? t('sync.error.rejected')
          : t('sync.error.server', {'status': e.status});
    } catch (e) {
      message = t('sync.error.connection', {'error': e});
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _message = message;
      });
    }
  }

  Widget _secret(
    TextEditingController controller,
    String label, {
    bool digits = false,
    String? error,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      obscureText: true,
      enableSuggestions: false,
      autocorrect: false,
      keyboardType: digits
          ? TextInputType.number
          : TextInputType.visiblePassword,
      decoration: InputDecoration(labelText: t(label), errorText: error),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final locked = _local('pin').isNotEmpty;
    final title = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('security.title')),
      ),
      body: PageBody(
        children: [
          Text(t('security.lock'), style: title),
          Text(t('security.lock_about')),
          gap,
          _secret(_pin, 'security.pin', digits: true),
          _secret(_again, 'security.pin_again', digits: true, error: _pinError),
          FilledButton(
            onPressed: _savePin,
            child: Text(t(locked ? 'security.change_pin' : 'security.set_pin')),
          ),
          if (locked && _fingerprintPossible)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('security.fingerprint')),
              value: _local('fingerprint') == '1',
              onChanged: (v) =>
                  setState(() => _set('fingerprint', v ? '1' : '')),
            ),
          if (locked)
            TextButton(
              onPressed: () => setState(() {
                _set('pin', '');
                _set('fingerprint', '');
              }),
              child: Text(t('security.remove_pin')),
            ),
          const Divider(height: 32),
          if (!_sync.loggedIn)
            Text(t('security.login_first'))
          else ...[
            Text(t('security.token'), style: title),
            if (DeviceSecurity.isSealed(_sync.farm.store.local('token')))
              Text(t('security.token.sealed'))
            else ...[
              Text(t('security.token.clear')),
              if (Platform.isLinux) Text(t('security.token.linux')),
            ],
            gap,
            Text(t('security.password'), style: title),
            Text(t('security.password_about')),
            gap,
            _secret(_old, 'security.old_password'),
            _secret(_new, 'security.new_password'),
            OutlinedButton(
              onPressed: _busy ? null : _changePassword,
              child: Text(t('security.password')),
            ),
            if (_message != null) ...[gap, Text(_message!)],
            if (_sync.isOwner) ..._accountSection(title),
            const Divider(height: 32),
            Text(t('security.devices'), style: title),
            if (_devices.isEmpty) Text(t('security.devices_none')),
            for (final d in _devices)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.devices),
                title: Text(d.name),
                subtitle: Text(
                  [
                    if (d.current) t('security.this_device'),
                    if (DateTime.tryParse(d.seen) case final seen?)
                      t('security.seen', {'date': formatDate(seen.toLocal())}),
                  ].join(' · '),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
