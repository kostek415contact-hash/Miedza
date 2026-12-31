part of 'fertilisation_form.dart';

class _CatalogDialog extends StatefulWidget {
  const _CatalogDialog({required this.type});

  /// Shown first; the others are one tap away.
  final FertiliserType type;

  @override
  State<_CatalogDialog> createState() => _CatalogDialogState();
}

class _CatalogDialogState extends State<_CatalogDialog> {
  String _query = '';
  late FertiliserType? _type = widget.type;

  Widget _chip(FertiliserType? type) => ChoiceChip(
    label: Text(type == null ? t('fert.all') : t('fert.type.${type.name}')),
    selected: _type == type,
    onSelected: (_) => setState(() => _type = type),
  );

  @override
  Widget build(BuildContext context) {
    final found = [
      for (final f in fertiliserCatalog)
        if ((_type == null || f.type == _type) &&
            catalogName(f).toLowerCase().contains(_query))
          f,
    ];
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (final x in FertiliserType.values) _chip(x),
                  _chip(null),
                ],
              ),
              TextField(
                decoration: InputDecoration(labelText: t('fert.search')),
                onChanged: (v) =>
                    setState(() => _query = v.trim().toLowerCase()),
              ),
              Expanded(
                child: ListView(
                  children: [
                    for (final group in FertiliserGroup.values)
                      if (found.any((f) => f.group == group)) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                          child: Text(
                            t('fert.group.${group.name}'),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        for (final f in found.where((f) => f.group == group))
                          ListTile(
                            title: Text(catalogName(f)),
                            subtitle: Text(composition(f)),
                            onTap: () => Navigator.pop(context, f),
                          ),
                      ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
