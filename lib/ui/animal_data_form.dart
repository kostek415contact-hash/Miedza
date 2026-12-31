part of 'animal_card.dart';

/// Who the animal is.
class AnimalDataForm extends StatefulWidget {
  const AnimalDataForm({
    super.key,
    required this.farm,
    required this.species,
    this.animal,
  });

  final Farm farm;
  final Species species;
  final Animal? animal;

  @override
  State<AnimalDataForm> createState() => _AnimalDataFormState();
}

class _AnimalDataFormState extends State<AnimalDataForm> {
  Animal? get old => widget.animal;
  late final bool _cattle = widget.species == Species.cattle;
  late final List<HerdKind> _kinds = [
    for (final k in HerdKind.values)
      if (k.species == widget.species) k,
  ];
  late HerdKind _kind = old?.kind ?? _kinds.first;
  late bool? _female = old?.female;
  late String _owner = old?.owner ?? '';
  late DateTime? _born = old?.born;
  late final _tag = TextEditingController(text: old?.tag);
  late final _name = TextEditingController(text: old?.name);
  late final _number = TextEditingController(text: '${old?.count ?? 1}');
  String? _error;

  @override
  void dispose() {
    _tag.dispose();
    _name.dispose();
    _number.dispose();
    super.dispose();
  }

  void _save() {
    final tag = cleanTag(_tag.text);
    if (tag.isEmpty) return setState(() => _error = t('error.required'));
    // the ear tag of cattle names the card, so it cannot be changed or repeated
    if (_cattle && old == null && widget.farm.animals.any((a) => a.id == tag)) {
      return setState(() => _error = t('herd.tag.taken'));
    }
    final female = _kind.female ?? _female;
    final base = old ?? Animal(id: _cattle ? tag : Store.newId(), kind: _kind);
    widget.farm.saveAnimal(
      base.change({
        'kind': _kind.name,
        'tag': tag,
        'name': _name.text.trim(),
        'female': female,
        'born': _born?.toIso8601String().substring(0, 10),
        'owner': _owner,
        'count': _kind.group ? int.tryParse(_number.text) ?? 1 : 1,
      }),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const FormFooter(),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t(old == null ? 'herd.animal.add' : 'herd.animal.edit')),
    ),
    body: PageBody(
      children: [
        DropdownButtonFormField<HerdKind>(
          initialValue: _kind,
          decoration: InputDecoration(labelText: t('herd.field.kind')),
          items: [
            for (final k in _kinds)
              DropdownMenuItem(
                value: k,
                child: Row(
                  children: [
                    FarmIcon(kindIcon(k)),
                    const SizedBox(width: 12),
                    Text(t('herd.kind.${k.name}')),
                  ],
                ),
              ),
          ],
          onChanged: (v) => setState(() => _kind = v!),
        ),
        gap,
        TextField(
          controller: _tag,
          enabled: !(_cattle && old != null),
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: t(
              widget.species == Species.pigs
                  ? 'herd.field.own_number'
                  : 'animal.tag',
            ),
            errorText: _error,
          ),
        ),
        gap,
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: t('herd.field.name')),
        ),
        gap,
        if (_kind.group) ...[
          TextField(
            controller: _number,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: t('animal.count')),
          ),
          gap,
        ],
        if (_kind.young) ...[
          SegmentedButton<bool>(
            emptySelectionAllowed: true,
            segments: [
              ButtonSegment(value: true, label: Text(t('animal.female'))),
              ButtonSegment(value: false, label: Text(t('animal.male'))),
            ],
            selected: {?_female},
            onSelectionChanged: (v) => setState(() => _female = v.firstOrNull),
          ),
          gap,
        ],
        if (widget.farm.presets('herd_owner').isNotEmpty) ...[
          DropdownButtonFormField<String>(
            initialValue: widget.farm.ownerName(_owner).isEmpty ? '' : _owner,
            decoration: InputDecoration(labelText: t('owner.field')),
            items: [
              DropdownMenuItem(value: '', child: Text(t('owner.mine'))),
              for (final o in widget.farm.presets('herd_owner'))
                DropdownMenuItem(value: o.id, child: Text(o.name)),
            ],
            onChanged: (v) => setState(() => _owner = v!),
          ),
          gap,
        ],
        DateField(
          label: t('herd.field.born'),
          value: _born,
          onChanged: (d) => setState(() => _born = d),
        ),
        gap,
        Text(t('herd.register_note')),
        gap,
        if (widget.farm.can('animal'))
          FilledButton(onPressed: _save, child: Text(t('action.save'))),
        if (old != null) ...[
          gap,
          if (widget.farm.mayRemove('animal'))
            OutlinedButton(
              onPressed: () async {
                final yes = await confirm(
                  context,
                  t('herd.card.delete'),
                  t('herd.card.delete.question'),
                  t('action.delete'),
                );
                if (!yes || !context.mounted) return;
                widget.farm.deleteAnimal(old!.id);
                Navigator.pop(context);
              },
              child: Text(t('herd.card.delete')),
            ),
        ],
      ],
    ),
  );
}
