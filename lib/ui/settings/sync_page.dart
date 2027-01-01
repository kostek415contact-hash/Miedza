import 'package:material_ui/material_ui.dart';

import '../../data/sync/sync_status.dart';
import '../../l10n/strings.dart';
import '../server/data_tab.dart';
import '../server/new_server_page.dart';
import '../server/pairing_page.dart';
import '../server/pill_tabs.dart';
import '../server/proxmox_tab.dart';
import '../server/server_common.dart';
import '../server/server_tab.dart';
import '../server/versions_tab.dart';
import '../common/stage.dart';

class SyncPage extends StatefulWidget {
  const SyncPage({super.key, required this.status});

  final SyncStatus status;

  @override
  State<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends State<SyncPage> {
  late final _server = TextEditingController(text: widget.status.sync.home);
  late final _email = TextEditingController(text: widget.status.sync.email);
  final _password = TextEditingController();

  @override
  void dispose() {
    for (final c in [_server, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  /// A scanned code is waiting for the other device to agree.
  bool _waiting = false;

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
    padding: const EdgeInsets.only(bottom: 4),
    child: TextField(
      controller: controller,
      keyboardType: keyboard,
      obscureText: hidden,
      autocorrect: false,
      enableSuggestions: !hidden,
      decoration: InputDecoration(labelText: t(label)),
    ),
  );

  static const _tabs = ['data', 'server', 'proxmox', 'versions'];

  static const _sections = ['data', 'server', 'new', 'versions'];
  int _section = 0;

  /// The wide layout: the sections in a menu at the side.
  Widget _wide(BuildContext context) => ListenableBuilder(
    listenable: widget.status,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final sync = widget.status.sync;
      final key = _sections[_section];
      return Scaffold(
        body: Row(
          children: [
            Container(
              width: 220,
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                border: Border(right: BorderSide(color: colors.outlineVariant)),
              ),
              padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 4,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                    child: Text(
                      'Miedza',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: colors.primary,
                      ),
                    ),
                  ),
                  for (var i = 0; i < _sections.length; i++)
                    Material(
                      color: i == _section
                          ? colors.primary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        title: Text(
                          t('side.${_sections[i]}'),
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: i == _section
                                ? colors.onPrimary
                                : colors.onSurface,
                          ),
                        ),
                        onTap: () => setState(() => _section = i),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Scaffold(
                bottomNavigationBar: const FormFooter(),
                appBar: AppBar(
                  automaticallyImplyLeading: false,
                  title: Text(t('side.$key')),
                ),
                body: switch (key) {
                  'data' => DataTab(
                    status: widget.status,
                    login: _loginForm,
                    wide: true,
                  ),
                  'server' => Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: ServerTab(
                          key: ValueKey('s${sync.email}'),
                          sync: sync,
                          wide: true,
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: ProxmoxTab(sync: sync, wide: true),
                      ),
                    ],
                  ),
                  'new' => NewServerPage(sync: sync, embedded: true),
                  _ => VersionsTab(
                    key: ValueKey('v${sync.email}'),
                    sync: sync,
                    wide: true,
                  ),
                },
              ),
            ),
          ],
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= wideLayout
      ? _wide(context)
      : _narrow(context);

  Widget _narrow(BuildContext context) => DefaultTabController(
    length: _tabs.length,
    child: Builder(
      builder: (context) {
        final controller = DefaultTabController.of(context);
        return ListenableBuilder(
          listenable: Listenable.merge([controller, widget.status]),
          builder: (context, _) => Scaffold(
            bottomNavigationBar: const FormFooter(),
            appBar: AppBar(
              automaticallyImplyLeading: false,
              title: Text(t('hub.title.${_tabs[controller.index]}')),
              bottom: PillTabs(
                labels: [for (final key in _tabs) t('hub.$key')],
                selected: controller.index,
                onSelected: controller.animateTo,
              ),
            ),
            body: TabBarView(
              children: [
                DataTab(status: widget.status, login: _loginForm),
                // a new account means a new server to ask
                ServerTab(
                  key: ValueKey('s${widget.status.sync.email}'),
                  sync: widget.status.sync,
                ),
                ProxmoxTab(sync: widget.status.sync),
                VersionsTab(
                  key: ValueKey('v${widget.status.sync.email}'),
                  sync: widget.status.sync,
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  Future<void> _scan() async {
    final found = await scanPairing(context);
    if (!mounted || found == null) return;
    _server.text = found.server;
    _email.text = found.email;
    // an older code or server: only the fields are filled in
    if (found.secret.isEmpty) return;
    setState(() => _waiting = true);
    await widget.status.join(
      found.server,
      found.email,
      found.secret,
      wanted: () => mounted && _waiting,
    );
    if (mounted) setState(() => _waiting = false);
  }

  List<Widget> _loginForm() => [
    Panel(
      title: t('sync.title'),
      children: [
        Text(t('sync.about')),
        if (canScan)
          OutlinedButton.icon(
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(t('pair.scan')),
            onPressed: widget.status.busy ? null : _scan,
          ),
        if (_waiting) ...[
          Text(t('pair.waiting')),
          TextButton(
            onPressed: () => setState(() => _waiting = false),
            child: Text(t('pair.cancel')),
          ),
        ],
        _field(_server, 'sync.server', keyboard: TextInputType.url),
        _field(_email, 'sync.email', keyboard: TextInputType.emailAddress),
        _field(_password, 'sync.password', hidden: true),
        FilledButton(
          onPressed: widget.status.busy ? null : _login,
          child: Text(t('sync.login')),
        ),
        OutlinedButton(
          onPressed: widget.status.busy ? null : _create,
          child: Text(t('sync.create')),
        ),
      ],
    ),
  ];
}
