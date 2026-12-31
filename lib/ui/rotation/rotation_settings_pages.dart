part of 'rotation_page.dart';

/// What the hints and the sums of the season are worked out from.
class RotationSettingsPage extends StatelessWidget {
  const RotationSettingsPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const FormFooter(),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t('rotation.settings')),
    ),
    body: PageBody(children: _settings(context)),
  );

  List<Widget> _settings(BuildContext context) {
    final wanted = _wantedOn(farm);
    Widget section(String title, List<Widget> children, [String? subtitle]) =>
        Card(
          child: ExpansionTile(
            shape: const Border(),
            title: Text(t(title)),
            subtitle: subtitle == null ? null : Text(subtitle),
            childrenPadding: const EdgeInsets.all(12),
            children: children,
          ),
        );
    return [
      section('rotation.fields', [
        for (final p in farm.parcels)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${p.number} · ${formatHectares(p.area)} ha'),
            subtitle: Text(_fieldSummary(p.id)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => RotationFieldPage(farm: farm, parcel: p),
              ),
            ),
          ),
      ]),
      section('planner.machines', [
        Text(t('planner.machines.hint')),
        _width('planner.seeder', farm.seeder, (v) {
          farm.setWidths(seeder: v, sprayWidth: farm.sprayWidth);
        }),
        _width('planner.sprayer', farm.sprayWidth, (v) {
          farm.setWidths(seeder: farm.seeder, sprayWidth: v);
        }),
        _width('planner.header', farm.header, farm.setHeader),
      ]),
      section('rotation.economy', [
        Text(t('rotation.economy.hint')),
        for (final key in cropCatalog.keys)
          if (wanted.contains(key)) _economy(key),
      ]),
    ];
  }

  Widget _width(String label, String value, ValueChanged<String> keep) =>
      TextFormField(
        initialValue: value,
        keyboardType: decimalKeyboard,
        inputFormatters: decimalInput,
        decoration: InputDecoration(labelText: t(label), suffixText: 'm'),
        onChanged: keep,
      );

  /// A number stored in a rule.
  Widget _number(String id, String field, String label, num? value) =>
      TextFormField(
        key: ValueKey('$id.$field'),
        initialValue: value == null ? '' : '$value'.replaceAll('.', ','),
        keyboardType: decimalKeyboard,
        inputFormatters: decimalInput,
        decoration: InputDecoration(labelText: t(label)),
        onChanged: (text) => farm.setRotationRule(id, {
          field: double.tryParse(text.replaceAll(',', '.')),
        }),
      );

  /// The yield tells how much to fertilise, the rate how much seed to buy.
  Widget _economy(String key) {
    final r = farm.rotationRule('crop:$key');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gap,
        Text(t(key)),
        Row(
          children: [
            Expanded(
              child: _number(
                'crop:$key',
                'yield',
                'rotation.eco.yield',
                r['yield'] as num?,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _number(
                'crop:$key',
                'seed',
                'rotation.eco.seed',
                (r['seed'] as num?) ?? seedRates[key],
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _fieldSummary(String id) {
    final banned = farm.bannedOn(id);
    final parts = [
      if (banned.isNotEmpty)
        t('rotation.field.without', {
          'list': banned.map((k) => t(k)).join(', '),
        }),
      for (final d in _diseasesOn(farm, id)) t('rotation.disease.${d.name}'),
    ];
    return parts.isEmpty ? t('rotation.field.any') : parts.join(' · ');
  }
}

/// What should not grow on one parcel, and what grew there.
class RotationFieldPage extends StatelessWidget {
  const RotationFieldPage({
    super.key,
    required this.farm,
    required this.parcel,
  });

  final Farm farm;
  final Parcel parcel;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final id = 'parcel:${parcel.id}';
      final banned = farm.bannedOn(parcel.id);
      final found = _diseasesOn(farm, parcel.id);
      final past = [
        for (final c in farm.crops)
          if (c.areaOn(parcel.id) > 0 && c.season <= farm.season) c,
      ]..sort((a, b) => b.season.compareTo(a.season));
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(parcel.number),
        ),
        body: PageBody(
          children: [
            Text(t('rotation.field.ban')),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final key in cropCatalog.keys)
                  if (groupOf(key) != CropGroup.fruit)
                    FilterChip(
                      label: Text(t(key)),
                      selected: banned.contains(key),
                      onSelected: (on) => farm.setBanned(parcel.id, {
                        ...banned.where((k) => k != key),
                        if (on) key,
                      }),
                    ),
              ],
            ),
            gap,
            Text(t('rotation.diseases')),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final d in Disease.values)
                  FilterChip(
                    label: Text(t('rotation.disease.${d.name}')),
                    selected: found.contains(d),
                    onSelected: (on) => farm.setRotationRule(id, {
                      'diseases': [
                        for (final x in found)
                          if (x != d) x.name,
                        if (on) d.name,
                      ],
                    }),
                  ),
              ],
            ),
            gap,
            Text(t('rotation.field.history')),
            for (final c in past)
              Text(
                [
                  '${c.season}: ${c.name}',
                  if (c.variety.isNotEmpty) c.variety,
                  if (c.yieldPerHa.isNotEmpty) '${c.yieldPerHa} t/ha',
                ].join(' · '),
              ),
            if (past.isEmpty) const Text('—'),
          ],
        ),
      );
    },
  );
}
