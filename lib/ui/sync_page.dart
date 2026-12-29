import 'package:material_ui/material_ui.dart';

import '../data/sync_status.dart';
import '../l10n/strings.dart';
import 'changes_page.dart';
import 'role_names.dart';
import 'widgets.dart';

class SyncPage extends StatefulWidget {
  const SyncPage({super.key, required this.status});

  final SyncStatus status;

  @override
  State<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends State<SyncPage> {
  late final _server = TextEditingController(text: widget.status.sync.server);
  late final _email = TextEditingController(text: widget.status.sync.email);
  final _password = TextEditingController();

  @override
  void dispose() {
    for (final c in [_server, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _login() async {
    await widget.status.login(_server.text, _email.text, _password.text);
    if (mounted && widget.status.sync.loggedIn) _password.clear();
  }

  Future<void> _create() async {
    await widget.status.createAccount(
      _server.text,
      _email.text,
      _password.text,
    );
    if (mounted && widget.status.sync.loggedIn) _password.clear();
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboard,
    bool hidden = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      keyboardType: keyboard,
      obscureText: hidden,
      autocorrect: false,
      enableSuggestions: !hidden,
      decoration: InputDecoration(labelText: t(label)),
    ),
  );

  Widget _changes(BuildContext context) {
    final farm = widget.status.sync.farm;
    final count = farm.store.conflicts().length;
    return OutlinedButton.icon(
      icon: Icon(count > 0 ? Icons.warning_amber : Icons.history),
      label: Text(
        count > 0
            ? t('changes.open_check', {'count': count})
            : t('changes.open'),
      ),
      onPressed: () async {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => ChangesPage(farm: farm)),
        );
        if (mounted) setState(() {});
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('sync.title'))),
    body: ListenableBuilder(
      listenable: widget.status,
      builder: (context, _) {
        final status = widget.status, sync = status.sync;
        final last = DateTime.tryParse(sync.lastSync);
        final message = status.message;
        return PageBody(
          children: [
            Text(t('sync.about')),
            gap,
            if (sync.loggedIn) ...[
              Text(
                t('sync.account', {'email': sync.email, 'server': sync.server}),
              ),
              if (!sync.isOwner)
                Text(
                  ['viewer', 'blocked'].contains(sync.role)
                      ? t('role.about.${sync.role}')
                      : t('role.about.custom', {'role': roleName(sync.role)}),
                ),
              Text(
                last == null
                    ? t('sync.never')
                    : t('sync.last', {
                        'date': formatDate(last),
                        'time':
                            '${last.hour}:'
                            '${last.minute.toString().padLeft(2, '0')}',
                      }),
              ),
              gap,
              FilledButton(
                onPressed: status.busy ? null : status.now,
                child: Text(t('sync.now')),
              ),
              gap,
              OutlinedButton(
                onPressed: status.busy ? null : status.logout,
                child: Text(t('sync.logout')),
              ),
            ] else ...[
              _field(_server, 'sync.server', keyboard: TextInputType.url),
              _field(
                _email,
                'sync.email',
                keyboard: TextInputType.emailAddress,
              ),
              _field(_password, 'sync.password', hidden: true),
              FilledButton(
                onPressed: status.busy ? null : _login,
                child: Text(t('sync.login')),
              ),
              gap,
              OutlinedButton(
                onPressed: status.busy ? null : _create,
                child: Text(t('sync.create')),
              ),
            ],
            if (status.busy) ...[gap, const LinearProgressIndicator()],
            if (message != null) ...[gap, Text(t(message.key, message.args))],
            gap,
            _changes(context),
          ],
        );
      },
    ),
  );
}
