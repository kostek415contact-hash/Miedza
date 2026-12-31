import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../data/device/device_security.dart';
import '../../data/sync/proxmox.dart';
import '../../data/sync/sync.dart';
import '../../l10n/strings.dart';
import '../common/widgets.dart' show gap;
import 'server_common.dart';

/// Start, stop, resources and snapshots of the container on Proxmox. The API
/// token stays on this device.
class ProxmoxTab extends StatefulWidget {
  const ProxmoxTab({super.key, required this.sync, this.wide = false});

  final Sync sync;
  final bool wide;

  @override
  State<ProxmoxTab> createState() => _ProxmoxTabState();
}

class _ProxmoxTabState extends State<ProxmoxTab> {
  final _host = TextEditingController();
  final _token = TextEditingController();
  final _security = DeviceSecurity();
  Proxmox? _api;
  List<PveContainer> _all = const [];
  PveContainer? _chosen;
  Map<String, Object?> _status = const {};
  List<({String name, int time})> _snapshots = const [];
  String? _message;
  bool _busy = false;

  Sync get sync => widget.sync;

  @override
  void initState() {
    super.initState();
    unawaited(_restore());
  }

  @override
  void dispose() {
    _host.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final saved = sync.farm.store.local('proxmox');
    if (saved.isEmpty) return;
    final j = jsonDecode(saved) as Map;
    final token = await _security.open('${j['token']}');
    if (!mounted) return;
    if (token.isEmpty) {
      if (DeviceSecurity.canReturn('${j['token']}')) {
        setState(() => _message = t('sync.error.keyring'));
      }
      return;
    }
    _api = Proxmox(
      host: '${j['host']}',
      token: token,
      fingerprint: '${j['fingerprint']}',
    );
    _host.text = '${j['host']}';
    await _run(() => _load(j['id'] as int?));
  }

  Future<void> _keep() async {
    final api = _api!;
    sync.farm.store.setLocal(
      'proxmox',
      jsonEncode({
        'host': api.host,
        'token': await _security.seal(
          api.token,
          slot: 'proxmox-${sync.farm.store.device}',
        ),
        'fingerprint': api.fingerprint,
        'id': _chosen?.id,
      }),
    );
  }

  Future<void> _run(Future<void> Function() action) async {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } on ProxmoxException catch (e) {
      _message = '${t(e.key)} ${e.detail}';
    } on UnknownCertificate catch (e) {
      if (mounted && await _accept(e.fingerprint)) {
        _api = Proxmox(
          host: _api!.host,
          token: _api!.token,
          fingerprint: e.fingerprint,
        );
        return _run(action);
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<bool> _accept(String fingerprint) => sure(
    context,
    t(
      _api!.fingerprint.isEmpty ? 'pve.certificate' : 'pve.certificate.changed',
      {'fingerprint': fingerprint},
    ),
    t('pve.trust'),
  );

  Future<void> _load([int? id]) async {
    _all = await _api!.containers();
    if (_all.isEmpty) throw ProxmoxException('pve.error.none');
    final wanted = id ?? _chosen?.id;
    _chosen =
        _all.where((c) => c.id == wanted).firstOrNull ??
        _all.where((c) => c.name == 'miedza').firstOrNull ??
        _all.first;
    _status = await _api!.status(_chosen!);
    _snapshots = await _api!.snapshots(_chosen!);
    await _keep();
  }

  Future<void> _connect() {
    _api = Proxmox(host: _host.text.trim(), token: _token.text.trim());
    return _run(() async {
      await _load();
      _token.clear();
    });
  }

  /// A task of Proxmox runs on after the answer; give it a moment.
  Future<void> _change(Future<void> Function() action) => _run(() async {
    await action();
    await Future<void>.delayed(const Duration(seconds: 3));
    await _load();
  });

  Future<void> _ask(
    String question,
    String label,
    Future<void> Function() action,
  ) async {
    if (await sure(context, question, label)) await _change(action);
  }

  Future<void> _resources() async {
    var cores = (_status['cpus'] as num? ?? 1).toInt();
    var memory = (_status['maxmem'] as num? ?? 0) ~/ (1024 * 1024);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => AlertDialog(
          title: Text(t('pve.resize')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: cores,
                decoration: InputDecoration(labelText: t('pve.cores')),
                items: [
                  for (final n in {1, 2, 4, cores}.toList()..sort())
                    DropdownMenuItem(value: n, child: Text('$n')),
                ],
                onChanged: (v) => set(() => cores = v!),
              ),
              DropdownButtonFormField<int>(
                initialValue: memory,
                decoration: InputDecoration(labelText: t('pve.memory_mb')),
                items: [
                  for (final n in {
                    256,
                    512,
                    1024,
                    2048,
                    memory,
                  }.toList()..sort())
                    DropdownMenuItem(value: n, child: Text('$n')),
                ],
                onChanged: (v) => set(() => memory = v!),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t('action.cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t('action.save')),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await _change(() => _api!.resize(_chosen!, cores: cores, memory: memory));
    }
  }

  Widget _meter(String label, num used, num all, String text) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 4,
    children: [
      line(label, text),
      LinearProgressIndicator(value: all > 0 ? used / all : 0),
    ],
  );

  List<Widget> _container(PveContainer c) {
    num n(String key) => _status[key] as num? ?? 0;
    final running = _status['status'] == 'running';
    Widget power(String key, VoidCallback? onPressed) => OutlinedButton(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),
      onPressed: onPressed,
      child: Text(t(key), maxLines: 1),
    );
    return [
      Panel(
        good: true,
        title: t('pve.container', {'id': c.id, 'name': c.name}),
        trailing: Text(
          t(running ? 'pve.running' : 'pve.stopped'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        children: [
          if (_all.length > 1)
            DropdownButtonFormField<int>(
              key: ValueKey(c.id),
              initialValue: c.id,
              items: [
                for (final x in _all)
                  DropdownMenuItem(
                    value: x.id,
                    child: Text('${x.id} · ${x.name}'),
                  ),
              ],
              onChanged: _busy ? null : (v) => _run(() => _load(v)),
            ),
          hint(context, c.node),
          side([
            power(
              'pve.start',
              _busy || running
                  ? null
                  : () => _change(() => _api!.power(c, 'start')),
            ),
            power(
              'pve.reboot',
              _busy || !running
                  ? null
                  : () => _ask(
                      t('pve.reboot.question'),
                      t('pve.reboot'),
                      () => _api!.power(c, 'reboot'),
                    ),
            ),
            power(
              'pve.shutdown',
              _busy || !running
                  ? null
                  : () => _ask(
                      t('pve.shutdown.question'),
                      t('pve.shutdown'),
                      () => _api!.power(c, 'shutdown'),
                    ),
            ),
          ]),
        ],
      ),
      Panel(
        children: [
          _meter(
            t('pve.cpu'),
            n('cpu'),
            1,
            '${(n('cpu') * 100).round()}% · ${n('cpus').toInt()}',
          ),
          _meter(
            t('pve.memory'),
            n('mem'),
            n('maxmem'),
            '${sizeText(n('mem'))} / ${sizeText(n('maxmem'))}',
          ),
          _meter(
            t('srv.disk'),
            n('disk'),
            n('maxdisk'),
            '${sizeText(n('disk'))} / ${sizeText(n('maxdisk'))}',
          ),
          OutlinedButton(
            onPressed: _busy ? null : _resources,
            child: Text(t('pve.resize')),
          ),
        ],
      ),
      Panel(
        title: t('pve.snapshots'),
        children: [
          for (final s in _snapshots.take(5))
            line(s.name, s.time == 0 ? '' : timeText(s.time)),
          side([
            FilledButton(
              onPressed: _busy
                  ? null
                  : () {
                      final now = DateTime.now();
                      String two(int v) => '$v'.padLeft(2, '0');
                      final name =
                          'miedza-${now.year}${two(now.month)}'
                          '${two(now.day)}-${two(now.hour)}'
                          '${two(now.minute)}${two(now.second)}';
                      _change(() => _api!.snapshot(c, name));
                    },
              child: Text(t('pve.snapshot')),
            ),
            OutlinedButton(
              onPressed: _busy || _snapshots.isEmpty
                  ? null
                  : () async {
                      final name = await choose<String>(
                        context,
                        t('pve.rollback.pick'),
                        [
                          for (final s in _snapshots)
                            (
                              value: s.name,
                              label: s.name,
                              detail: s.time == 0 ? null : timeText(s.time),
                            ),
                        ],
                      );
                      if (name == null || !mounted) return;
                      await _ask(
                        t('pve.rollback.question', {'name': name}),
                        t('pve.rollback'),
                        () => _api!.rollback(c, name),
                      );
                    },
              child: Text(t('pve.rollback.more')),
            ),
          ]),
          hint(context, t('pve.rollback.note')),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final cards = _chosen == null ? const <Widget>[] : _container(_chosen!);
    final below = [
      if (_busy) ...[const LinearProgressIndicator(), gap],
      if (_message != null) ...[Text(_message!), gap],
      if (_chosen != null)
        Panel(
          warn: true,
          title: t('pve.access'),
          children: [
            Text(t('pve.access.about')),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      final saved = sync.farm.store.local('proxmox');
                      if (saved.isNotEmpty) {
                        final token = (jsonDecode(saved) as Map)['token'];
                        unawaited(_security.forget('$token'));
                      }
                      sync.farm.store.setLocal('proxmox', '');
                      _chosen = null;
                      _api = null;
                    }),
              child: Text(t('pve.forget')),
            ),
          ],
        ),
    ];
    return Columns(
      wide: widget.wide,
      columns: [
        [
          // the snapshots are the last card: a column of their own when wide
          ...cards.take(cards.isEmpty ? 0 : cards.length - 1),
          if (_chosen == null)
            Panel(
              title: t('pve.connect'),
              children: [
                Text(t('pve.about')),
                TextField(
                  controller: _host,
                  autocorrect: false,
                  decoration: InputDecoration(labelText: t('pve.host')),
                ),
                TextField(
                  controller: _token,
                  obscureText: true,
                  autocorrect: false,
                  decoration: InputDecoration(labelText: t('pve.token')),
                ),
                FilledButton(
                  onPressed: _busy ? null : _connect,
                  child: Text(t('pve.connect')),
                ),
              ],
            ),
          if (widget.wide) ...below,
        ],
        [if (cards.isNotEmpty) cards.last, if (!widget.wide) ...below],
      ],
    );
  }
}
