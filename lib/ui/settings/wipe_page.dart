import 'package:material_ui/material_ui.dart';

import '../../data/sync/server_api.dart';
import '../../data/sync/sync.dart';
import '../../data/sync/sync_status.dart';
import '../../l10n/strings.dart';
import '../animals/herd_plan.dart' show foldText;
import 'sync_page.dart';
import '../common/widgets.dart';
import '../common/stage.dart';

/// Empties the database. With a server account: the server and every device,
/// after its password. Without one: this device, after typing a word.
class WipePage extends StatefulWidget {
  const WipePage({super.key, required this.status});

  final SyncStatus status;

  @override
  State<WipePage> createState() => _WipePageState();
}

class _WipePageState extends State<WipePage> {
  final _input = TextEditingController();
  var _busy = false;
  String? _message;

  Sync get _sync => widget.status.sync;

  bool get _server => _sync.loggedIn;

  Future<void> _logIn() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => SyncPage(status: widget.status)),
    );
    if (mounted) setState(_input.clear);
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  bool get _ready => _server
      ? _input.text.isNotEmpty
      : foldText(_input.text) == foldText(t('wipe.word'));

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
        await _sync.wipe(_input.text);
      } else {
        _sync.farm.wipe();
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
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('wipe.title')),
      ),
      body: PageBody(
        children: [
          Text(t(_server ? 'wipe.about.server' : 'wipe.about.device')),
          gap,
          if (!_server) ...[
            OutlinedButton.icon(
              onPressed: _busy ? null : _logIn,
              icon: const Icon(Icons.login),
              label: Text(t('wipe.log_in')),
            ),
            gap,
          ],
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
