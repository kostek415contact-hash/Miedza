import 'package:material_ui/material_ui.dart';

import '../data/server_api.dart';
import '../data/sync.dart';
import '../l10n/strings.dart';
import 'widgets.dart';

/// Empties the database. With a server account: the server and every device,
/// after its password. Without one: this device, after typing a word.
class WipePage extends StatefulWidget {
  const WipePage({super.key, required this.sync});

  final Sync sync;

  @override
  State<WipePage> createState() => _WipePageState();
}

class _WipePageState extends State<WipePage> {
  final _input = TextEditingController();
  var _busy = false;
  String? _message;

  late final bool _server = widget.sync.loggedIn;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  bool get _ready => _server
      ? _input.text.isNotEmpty
      : _input.text.trim().toUpperCase() == t('wipe.word');

  Future<void> _wipe() async {
    if (!await confirm(
          context,
          t('wipe.title'),
          t(_server ? 'wipe.question.server' : 'wipe.question.device'),
          t('wipe.action'),
        ) ||
        !mounted) {
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (_server) {
        await widget.sync.wipe(_input.text);
      } else {
        widget.sync.farm.wipe();
      }
      _input.clear();
      _message = t('wipe.done');
    } on ServerException catch (e) {
      _message = switch (e.status) {
        400 => t('wipe.password'),
        404 => t('ver.old_panel'),
        409 => t('wipe.no_copy'),
        429 => t('sync.error.too_many'),
        _ => t('sync.error.server', {'status': e.status}),
      };
    } on FormatException catch (e) {
      _message = t(e.message);
    } catch (e) {
      _message = t('sync.error.connection', {'error': e});
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: Text(t('wipe.title'))),
      body: PageBody(
        children: [
          Text(t(_server ? 'wipe.about.server' : 'wipe.about.device')),
          gap,
          TextField(
            controller: _input,
            enabled: !_busy,
            obscureText: _server,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: _server
                  ? t('wipe.enter_password')
                  : t('wipe.enter_word', {'word': t('wipe.word')}),
            ),
          ),
          gap,
          if (_busy) ...[const LinearProgressIndicator(), gap],
          if (_message != null) ...[Text(_message!), gap],
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: _busy || !_ready ? null : _wipe,
            child: Text(t('wipe.action')),
          ),
        ],
      ),
    ),
  );
}
