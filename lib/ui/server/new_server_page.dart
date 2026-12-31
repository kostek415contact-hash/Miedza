import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/sync/lan_search.dart';
import '../../data/sync/local_server.dart';
import '../../data/sync/sync.dart';
import '../../l10n/strings.dart';
import '../common/widgets.dart' show gap;
import 'pill_tabs.dart';
import 'server_common.dart';
import '../common/stage.dart';

const proxmoxCommand =
    'bash -c "\$(curl -fsSL https://raw.githubusercontent.com/'
    'kostek415contact-hash/Miedza/main/tools/proxmox-miedza.sh)"';

/// How to get a server: on Proxmox, on this computer, or find one which runs.
class NewServerPage extends StatefulWidget {
  const NewServerPage({super.key, required this.sync, this.embedded = false});

  /// Shown beside the menu of the wide layout, without a bar of its own.
  final bool embedded;

  final Sync sync;

  @override
  State<NewServerPage> createState() => _NewServerPageState();
}

class _NewServerPageState extends State<NewServerPage> {
  final _url = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  List<String>? _found;

  /// Proxmox, this computer or a server which already runs.
  int _way = 0;
  String? _message;
  bool _busy = false;

  LocalServer? get _local => Platform.isLinux
      ? LocalServer(Platform.environment['HOME'] ?? '.')
      : null;

  @override
  void dispose() {
    _url.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String?> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    String? message;
    try {
      message = await action();
    } catch (e) {
      message = t('new.error', {'error': e});
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _message = message;
      });
    }
  }

  Future<String?> _search() async {
    final found = await findServers();
    if (mounted) setState(() => _found = found);
    return found.isEmpty ? t('new.none') : null;
  }

  Future<String?> _install(LocalServer local) async {
    await local.install();
    // the first account belongs to the owner; nobody else may come first
    if (_email.text.trim().isNotEmpty && !widget.sync.loggedIn) {
      await widget.sync.createAccount(
        LocalServer.url,
        _email.text,
        _password.text,
      );
      _password.clear();
    }
    return t('new.local.done');
  }

  Future<String?> _create() async {
    await widget.sync.createAccount(_url.text, _email.text, _password.text);
    _password.clear();
    return t('new.created');
  }

  Widget _input(
    TextEditingController controller,
    String label, {
    bool hidden = false,
  }) => TextField(
    controller: controller,
    obscureText: hidden,
    autocorrect: false,
    enableSuggestions: !hidden,
    decoration: InputDecoration(labelText: t(label)),
  );

  @override
  Widget build(BuildContext context) {
    final local = _local;
    final ways = ['proxmox', if (local != null) 'local', 'have'];
    final way = ways[_way.clamp(0, ways.length - 1)];
    final find = Panel(
      title: '${way == 'proxmox' ? '2. ' : '1. '}${t('new.find')}',
      children: [
        Text(t('new.have.about')),
        FilledButton(
          onPressed: _busy ? null : () => _run(_search),
          child: Text(t('new.search')),
        ),
        for (final url in _found ?? const <String>[])
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(url),
            trailing: const Icon(Icons.north_west),
            onTap: () => setState(() => _url.text = url),
          ),
        _input(_url, 'sync.server'),
      ],
    );
    Widget account(String step) => Panel(
      title: '$step ${t('new.account')}',
      children: [
        if (widget.sync.loggedIn)
          Text(t('new.account.done', {'email': widget.sync.email}))
        else ...[
          _input(_email, 'sync.email'),
          _input(_password, 'sync.password', hidden: true),
          FilledButton(
            onPressed: _busy ? null : () => _run(_create),
            child: Text(t('new.account.create')),
          ),
        ],
      ],
    );
    final command = Panel(
      title: '1. ${t('new.proxmox')}',
      children: [
        Text(t('new.proxmox.about')),
        const SelectableText(
          proxmoxCommand,
          style: TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
        OutlinedButton(
          onPressed: () =>
              Clipboard.setData(const ClipboardData(text: proxmoxCommand)),
          child: Text(t('new.copy')),
        ),
      ],
    );
    final here = local == null
        ? null
        : Panel(
            title: t('new.local'),
            children: [
              Text(t('new.local.about')),
              if (!widget.sync.loggedIn) ...[
                _input(_email, 'sync.email'),
                _input(_password, 'sync.password', hidden: true),
              ],
              FilledButton(
                onPressed: _busy ? null : () => _run(() => _install(local)),
                child: Text(
                  t(local.installed ? 'new.local.again' : 'new.local.start'),
                ),
              ),
              if (local.installed)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                          await local.remove();
                          return t('new.local.removed');
                        }),
                  child: Text(t('new.local.stop')),
                ),
            ],
          );
    final below = [
      if (_busy) ...[const LinearProgressIndicator(), gap],
      if (_message != null) Text(_message!),
    ];
    final body = Columns(
      wide: widget.embedded,
      columns: [
        [
          if (widget.embedded)
            Panel(
              title: t('new.where'),
              children: [
                RadioGroup<int>(
                  groupValue: ways.indexOf(way),
                  onChanged: (i) => setState(() {
                    _way = i!;
                    _message = null;
                  }),
                  child: Column(
                    children: [
                      for (var i = 0; i < ways.length; i++)
                        RadioListTile<int>(
                          contentPadding: EdgeInsets.zero,
                          value: i,
                          title: Text(t('new.way.${ways[i]}')),
                        ),
                    ],
                  ),
                ),
              ],
            ),
        ],
        [if (way == 'proxmox') command, if (way == 'local') ?here],
        [
          if (way != 'local') ...[
            find,
            account(way == 'proxmox' ? '3.' : '2.'),
          ],
          ...below,
        ],
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('new.title')),
        bottom: PillTabs(
          labels: [for (final key in ways) t('new.way.$key')],
          selected: ways.indexOf(way),
          onSelected: (i) => setState(() {
            _way = i;
            _message = null;
          }),
        ),
      ),
      body: body,
    );
  }
}
