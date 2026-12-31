import 'package:material_ui/material_ui.dart';

import '../../data/sync/server_api.dart';
import '../../data/sync/sync.dart';
import '../../l10n/strings.dart';
import 'role_names.dart';
import '../common/widgets.dart';
import '../common/stage.dart';

/// The owner's roles: how far each gets into every area.
class RolesPage extends StatefulWidget {
  const RolesPage({super.key, required this.sync});

  final Sync sync;

  @override
  State<RolesPage> createState() => _RolesPageState();
}

class _RolesPageState extends State<RolesPage> {
  final _name = TextEditingController();
  final _levels = <String, Level>{};
  Map<String, Set<String>> _roles = {};
  String? _editing, _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    for (final area in roleAreas.keys) {
      _levels[area] = _initial(area);
    }
    _run(_load);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final roles = await widget.sync.grants();
    if (mounted) setState(() => _roles = roles);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    String? message;
    try {
      await action();
    } on FormatException catch (e) {
      message = t(e.message);
    } on ServerException catch (e) {
      message = t('sync.error.server', {'status': e.status});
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

  /// A new role sees what every account saw before, without invoices.
  static Level _initial(String area) =>
      area == 'papers' ? Level.none : Level.view;

  void _edit(String? role) => setState(() {
    _editing = role;
    _name.text = role == null ? '' : roleName(role);
    for (final area in roleAreas.keys) {
      _levels[area] = role == null
          ? _initial(area)
          : levelOf(area, _roles[role]!);
    }
    _message = null;
  });

  Future<void> _save() => _run(() async {
    if (_levels.values.every((l) => l == Level.none)) {
      throw const FormatException('roles.no_area');
    }
    // a new name equal to an existing one would silently change that role
    final name = _editing ?? _name.text.trim();
    if (_editing == null &&
        _roles.keys.any(
          (r) => roleName(r).toLowerCase() == name.toLowerCase(),
        )) {
      throw const FormatException('roles.exists');
    }
    await widget.sync.saveRole(name, {
      for (final e in _levels.entries) ...levelKinds(e.key, e.value),
    });
    await _load();
    _edit(null);
  });

  Future<void> _remove() => _run(() async {
    final role = _editing!;
    if ((await widget.sync.accounts()).any((a) => a.role == role)) {
      throw const FormatException('roles.used');
    }
    await widget.sync.saveRole(role, {});
    await _load();
    _edit(null);
  });

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('roles.title')),
      ),
      body: PageBody(
        children: [
          Text(t('roles.about')),
          for (final role in _roles.keys.toList()..sort())
            ListTile(
              contentPadding: EdgeInsets.zero,
              selected: role == _editing,
              title: Text(roleName(role)),
              subtitle: Text(
                [
                  for (final area in roleAreas.keys)
                    if (levelOf(area, _roles[role]!) case final level
                        when level != Level.none)
                      '${t('roles.area.$area')}: ${t('roles.level.${level.name}')}',
                ].join(', '),
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _edit(role),
            ),
          const Divider(height: 32),
          Text(
            _editing == null
                ? t('roles.new')
                : t('roles.editing', {'name': roleName(_editing!)}),
            style: title,
          ),
          if (_editing == null)
            TextField(
              controller: _name,
              maxLength: 30,
              decoration: InputDecoration(labelText: t('roles.name')),
            ),
          for (final area in roleAreas.keys)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('roles.area.$area')),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final level in Level.values)
                          ChoiceChip(
                            label: Text(t('roles.level.${level.name}')),
                            selected: _levels[area] == level,
                            onSelected: (_) =>
                                setState(() => _levels[area] = level),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          gap,
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(t('action.save')),
          ),
          if (_editing != null) ...[
            gap,
            OutlinedButton(
              onPressed: _busy ? null : _remove,
              child: Text(t('roles.remove')),
            ),
            TextButton(
              onPressed: () => _edit(null),
              child: Text(t('action.cancel')),
            ),
          ],
          if (_busy) ...[gap, const LinearProgressIndicator()],
          if (_message != null) ...[gap, Text(_message!)],
        ],
      ),
    );
  }
}
