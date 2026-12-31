import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../domain/system/crdt.dart';
import '../../l10n/strings.dart';
import '../common/widgets.dart';
import '../common/stage.dart';

/// Fields changed differently on two devices, and the newest changes.
class ChangesPage extends StatelessWidget {
  const ChangesPage({super.key, required this.farm});

  final Farm farm;

  /// The word of the catalog, or the neutral key itself when there is none.
  String _word(String key, String raw) {
    final text = t(key);
    return text == key ? raw : text;
  }

  String _field(String path) {
    final name = path.split('~').first;
    return _word('field.$name', name);
  }

  String _record(String kind, String rid) {
    final data = farm.store.record(kind, rid)?.data;
    final name = data?['name'] ?? data?['number'] ?? data?['tag'];
    final label = _word('record.$kind', kind);
    return name is String && name.isNotEmpty ? '$label: $name' : label;
  }

  String _value(Object? v, {bool removed = false}) {
    if (removed || v == null || v == '' || v is List && v.isEmpty) {
      return t('changes.empty_value');
    }
    if (v is bool) return t(v ? 'changes.yes' : 'changes.no');
    if (v is Map) {
      return v.values.map(_value).join(', ');
    }
    if (v is List) return v.map(_value).join('; ');
    final text = '$v';
    // an outline or a long text does not fit a row
    return text.length > 60 ? '${text.substring(0, 60)}…' : text;
  }

  String _shown(String path, Object? v, {bool removed = false}) {
    // areas are kept in ares
    if (!removed && v is int && (path == 'area' || path == 'crop_area')) {
      return '${v ~/ 100},${'${v % 100}'.padLeft(2, '0')} ha';
    }
    return _value(v, removed: removed);
  }

  String _who(String device) => t(
    device == farm.store.device
        ? 'changes.this_device'
        : 'changes.other_device',
  );

  String _when(String hlc) {
    final d = DateTime.fromMillisecondsSinceEpoch(Hlc.millis(hlc));
    return '${formatDate(d)}, ${d.hour}:${'${d.minute}'.padLeft(2, '0')}';
  }

  void _resolve(Conflict c, Version v) {
    farm.store.resolve(c, v);
    farm.reload();
  }

  Widget _conflict(Conflict c) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${_record(c.kind, c.rid)} · ${_field(c.path)}'),
          for (final (i, v) in c.versions.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_shown(c.path, v.value, removed: v.removed)),
              subtitle: Text(
                [
                  '${_who(v.device)} · ${_when(v.hlc)}',
                  if (i == 0) t('changes.in_force'),
                ].join('\n'),
              ),
              trailing: TextButton(
                onPressed: () => _resolve(c, v),
                child: Text(t(i == 0 ? 'changes.keep' : 'changes.restore')),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _change(ChangeSet change) {
    final removal = change.ops[deletedPath];
    final lines = removal?.value == true
        ? [t('changes.removed')]
        : [
            for (final MapEntry(key: path, value: op) in change.ops.entries)
              if (path != deletedPath && !(op.value is List && op.base.isEmpty))
                '${_field(path)}: '
                    '${_shown(path, op.value, removed: op.removed)}',
          ];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(_record(change.kind, change.rid)),
      subtitle: Text(
        [
          ...lines.take(4),
          if (lines.length > 4) t('changes.more', {'count': lines.length - 4}),
          '${_who(change.device)} · ${_when(change.hlc)}',
        ].join('\n'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const FormFooter(),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t('changes.title')),
    ),
    body: ListenableBuilder(
      listenable: farm,
      builder: (context, _) {
        final conflicts = farm.store.conflicts();
        // settings stay on the device and say nothing here
        final history = farm.store
            .history()
            .where((c) => c.kind != 'setting')
            .toList();
        return PageBody(
          children: [
            if (conflicts.isNotEmpty) ...[
              Text(
                t('changes.to_check', {'count': conflicts.length}),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              gap,
              for (final c in conflicts) _conflict(c),
              gap,
            ],
            Text(
              t('changes.recent'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (history.isEmpty) ...[gap, Text(t('changes.none'))],
            for (final change in history) _change(change),
          ],
        );
      },
    ),
  );
}
