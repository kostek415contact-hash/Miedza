part of 'herd_plan.dart';

/// Name and number of places of a building.
class BuildingForm extends StatefulWidget {
  const BuildingForm({
    super.key,
    required this.farm,
    required this.species,
    this.building,
  });

  final Farm farm;
  final Species species;
  final Building? building;

  @override
  State<BuildingForm> createState() => _BuildingFormState();
}

class _BuildingFormState extends State<BuildingForm> {
  Building? get old => widget.building;
  late final bool _cattle = widget.species == Species.cattle;
  late final _name = TextEditingController(
    text: old?.name ?? t(buildingKind(widget.species)),
  );
  late int _rows = old?.rows ?? (_cattle ? 1 : 0);
  late int _perRow = old?.perRow ?? 4;
  late int _crates = old?.crates ?? 0;
  late int _pens = old?.pens ?? 2;
  late int _penSize = old?.penSize ?? (_cattle ? 4 : 10);
  late final Map<int, int> _penSizes = {...?old?.penSizes};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Widget _count(
    String key,
    int value,
    int min,
    int max,
    ValueChanged<int> set,
  ) => ListTile(
    title: Text(t(key)),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.outlined(
          tooltip: t('herd.less'),
          icon: const Icon(Icons.remove),
          onPressed: value > min ? () => setState(() => set(value - 1)) : null,
        ),
        SizedBox(width: 36, child: Text('$value', textAlign: TextAlign.center)),
        IconButton.outlined(
          tooltip: t('herd.more'),
          icon: const Icon(Icons.add),
          onPressed: value < max ? () => setState(() => set(value + 1)) : null,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const FormFooter(),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t('herd.building.edit')),
    ),
    body: PageBody(
      children: [
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: t('herd.building.name')),
        ),
        gap,
        if (_cattle) ...[
          _count('herd.building.rows', _rows, 0, 6, (v) => _rows = v),
          _count('herd.building.per_row', _perRow, 1, 40, (v) => _perRow = v),
        ] else if (widget.species == Species.pigs)
          _count('herd.building.crates', _crates, 0, 40, (v) => _crates = v),
        _count('herd.building.pens', _pens, 0, 40, (v) => _pens = v),
        _count('herd.building.pen_size', _penSize, 1, 200, (v) => _penSize = v),
        if (_pens > 0)
          ExpansionTile(
            title: Text(t('herd.building.own_sizes')),
            children: [
              for (var i = 0; i < _pens; i++)
                ListTile(
                  title: Text(placeLabel('p$i')),
                  trailing: SizedBox(
                    width: 90,
                    child: TextFormField(
                      key: ValueKey('pen $i'),
                      initialValue: '${_penSizes[i] ?? ''}',
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      decoration: InputDecoration(hintText: '$_penSize'),
                      onChanged: (v) {
                        final n = int.tryParse(v.trim()) ?? 0;
                        n > 0 ? _penSizes[i] = n : _penSizes.remove(i);
                      },
                    ),
                  ),
                ),
            ],
          ),
        gap,
        if (widget.farm.can('building'))
          FilledButton(
            onPressed: () {
              final name = _name.text.trim();
              final b = Building(
                id: old?.id ?? Store.newId(),
                name: name.isEmpty ? t(buildingKind(widget.species)) : name,
                species: widget.species,
                rows: _rows,
                perRow: _perRow,
                crates: _crates,
                pens: _pens,
                penSize: _penSize,
                penSizes: {
                  for (final e in _penSizes.entries)
                    if (e.key < _pens) e.key: e.value,
                },
              );
              widget.farm.saveBuilding(b);
              Navigator.pop(context, b.id);
            },
            child: Text(t('action.save')),
          ),
        if (old != null) ...[
          gap,
          if (widget.farm.mayRemove('building'))
            OutlinedButton(
              onPressed: () async {
                final yes = await confirm(
                  context,
                  t('action.delete'),
                  t('herd.building.delete'),
                  t('action.delete'),
                );
                if (!yes || !context.mounted) return;
                widget.farm.deleteBuilding(old!.id);
                Navigator.pop(context);
              },
              child: Text(t('action.delete')),
            ),
        ],
      ],
    ),
  );
}
