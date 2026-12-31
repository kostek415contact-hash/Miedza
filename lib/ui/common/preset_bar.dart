import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/core/store.dart';
import '../../domain/records/preset.dart';
import '../../l10n/strings.dart';
import 'widgets.dart';

/// The saved sets of a form: one tap fills it, and what is in it now can be
/// saved under a name.
class PresetBar extends StatefulWidget {
  const PresetBar({
    super.key,
    required this.farm,
    required this.form,
    required this.current,
    required this.apply,
  });

  final Farm farm;
  final String form;

  /// What the form holds now; null when there is nothing worth saving.
  final Map<String, Object?>? Function() current;
  final void Function(Map<String, Object?> data) apply;

  @override
  State<PresetBar> createState() => _PresetBarState();
}

class _PresetBarState extends State<PresetBar> {
  Future<void> _save() async {
    final data = widget.current();
    if (data == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('preset.empty'))));
      return;
    }
    var typed = '';
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('preset.save')),
        content: TextField(
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: t('preset.name')),
          onChanged: (v) => typed = v,
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('action.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, typed),
            child: Text(t('action.save')),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    // the same name replaces the set
    final old = widget.farm
        .presets(widget.form)
        .where((x) => x.name.toLowerCase() == name.trim().toLowerCase())
        .firstOrNull;
    widget.farm.savePreset(
      Preset(
        id: old?.id ?? Store.newId(),
        form: widget.form,
        name: name.trim(),
        data: data,
      ),
    );
    setState(() {});
  }

  Future<void> _delete(Preset x) async {
    final yes = await confirm(
      context,
      t('action.delete'),
      t('preset.confirm_delete', {'name': x.name}),
      t('action.delete'),
    );
    if (!yes || !mounted) return;
    widget.farm.deletePreset(x.id);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final x in widget.farm.presets(widget.form))
          InputChip(
            label: Text(x.name),
            onPressed: () => widget.apply(x.data),
            onDeleted: widget.farm.mayRemove('preset')
                ? () => _delete(x)
                : null,
          ),
        if (widget.farm.can('preset'))
          ActionChip(
            avatar: const Icon(Icons.bookmark_add_outlined),
            label: Text(t('preset.save')),
            onPressed: _save,
          ),
      ],
    ),
  );
}
