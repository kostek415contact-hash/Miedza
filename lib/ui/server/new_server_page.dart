import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/lan_search.dart';
import '../../data/local_server.dart';
import '../../data/sync.dart';
import '../../l10n/strings.dart';
import '../widgets.dart';
import 'server_common.dart';

const proxmoxCommand =
    'bash -c "\$(curl -fsSL https://raw.githubusercontent.com/'
    'kostek415contact-hash/Miedza/main/tools/proxmox-miedza.sh)"';

/// How to get a server: on Proxmox, on this computer, or find one which runs.
class NewServerPage extends StatefulWidget {
  const NewServerPage({super.key, required this.sync});

  final Sync sync;

  @override
  State<NewServerPage> createState() => _NewServerPageState();
}

class _NewServerPageState extends State<NewServerPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  List<String>? _found;
  String? _message;
  bool _busy = false;

  LocalServer? get _local => Platform.isLinux
      ? LocalServer(Platform.environment['HOME'] ?? '.')
      : null;

  @override
  void dispose() {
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

  @override
  Widget build(BuildContext context) {
    final local = _local;
    return Scaffold(
      appBar: AppBar(title: Text(t('new.title'))),
      body: PageBody(
        children: [
          Panel(
            title: t('new.proxmox'),
            children: [
              Text(t('new.proxmox.about')),
              const SelectableText(
                proxmoxCommand,
                style: TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.copy),
                label: Text(t('new.copy')),
                onPressed: () => Clipboard.setData(
                  const ClipboardData(text: proxmoxCommand),
                ),
              ),
            ],
          ),
          if (local != null)
            Panel(
              title: t('new.local'),
              children: [
                Text(t('new.local.about')),
                if (!widget.sync.loggedIn) ...[
                  TextField(
                    controller: _email,
                    decoration: InputDecoration(labelText: t('sync.email')),
                  ),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    decoration: InputDecoration(labelText: t('sync.password')),
                  ),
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
            ),
          Panel(
            title: t('new.have'),
            children: [
              Text(t('new.have.about')),
              OutlinedButton.icon(
                icon: const Icon(Icons.search),
                label: Text(t('new.search')),
                onPressed: _busy ? null : () => _run(_search),
              ),
              for (final url in _found ?? const <String>[])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(url),
                  trailing: const Icon(Icons.copy),
                  onTap: () => Clipboard.setData(ClipboardData(text: url)),
                ),
            ],
          ),
          if (_busy) ...[const LinearProgressIndicator(), gap],
          if (_message != null) Text(_message!),
        ],
      ),
    );
  }
}
