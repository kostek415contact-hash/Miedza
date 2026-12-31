part of 'rotation_page.dart';

/// Asks for several crops on one parcel and the hectares of each. Returns
/// nothing when given up.
Future<Map<String, Ares>?> _askSplit(
  BuildContext context,
  Parcel parcel,
  Map<String, Ares> start,
) => showDialog<Map<String, Ares>>(
  context: context,
  builder: (_) => _SplitDialog(parcel: parcel, start: start),
);

/// The first crop and a half of the parcel for each of two.
Map<String, Ares> _halves(Parcel p, String? first) {
  final a = first ?? 'crops.spring_barley';
  final b = a == 'crops.winter_wheat'
      ? 'crops.winter_triticale'
      : 'crops.winter_wheat';
  return {a: p.usable - p.usable ~/ 2, b: p.usable ~/ 2};
}

class _SplitDialog extends StatefulWidget {
  const _SplitDialog({required this.parcel, required this.start});

  final Parcel parcel;
  final Map<String, Ares> start;

  @override
  State<_SplitDialog> createState() => _SplitState();
}

class _SplitState extends State<_SplitDialog> {
  late final _rows = [
    for (final e in widget.start.entries)
      (crop: e.key, area: TextEditingController(text: formatHectares(e.value))),
  ];

  @override
  void dispose() {
    for (final r in _rows) {
      r.area.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final areas = <Ares>[
      for (final r in _rows) parseHectares(r.area.text) ?? 0,
    ];
    final left = widget.parcel.usable - areas.fold<Ares>(0, (a, b) => a + b);
    final ok =
        _rows.isNotEmpty &&
        left >= 0 &&
        areas.every((a) => a > 0) &&
        {for (final r in _rows) r.crop}.length == _rows.length;
    return AlertDialog(
      title: Text(t('parcel.title', {'number': widget.parcel.number})),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, row) in _rows.indexed)
              Row(
                children: [
                  Expanded(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: row.crop,
                      items: [
                        for (final key in cropCatalog.keys)
                          if (groupOf(key) != CropGroup.fruit)
                            DropdownMenuItem(value: key, child: Text(t(key))),
                      ],
                      onChanged: (v) =>
                          setState(() => _rows[i] = (crop: v!, area: row.area)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 76,
                    child: TextField(
                      controller: row.area,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(suffixText: 'ha'),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: t('planner.remove'),
                    onPressed: () => setState(() => _rows.removeAt(i)),
                  ),
                ],
              ),
            TextButton.icon(
              icon: const Icon(Icons.add),
              label: Text(t('planner.add')),
              onPressed: () => setState(
                () => _rows.add((
                  crop: cropCatalog.keys.firstWhere(
                    (k) =>
                        groupOf(k) != CropGroup.fruit &&
                        !_rows.any((r) => r.crop == k),
                  ),
                  area: TextEditingController(
                    text: left > 0 ? formatHectares(left) : '',
                  ),
                )),
              ),
            ),
            Text(
              t(left < 0 ? 'rotation.split.over' : 'rotation.split.left', {
                'area': formatHectares(left.abs()),
              }),
              style: TextStyle(
                color: left < 0 ? Theme.of(context).colorScheme.error : null,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          onPressed: ok
              ? () => Navigator.pop(context, {
                  for (final (i, r) in _rows.indexed) r.crop: areas[i],
                })
              : null,
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}
