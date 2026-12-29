part of 'rotation_page.dart';

/// The finer settings of the automatic rotation.
class RotationSettingsPage extends StatelessWidget {
  const RotationSettingsPage({super.key, required this.farm});

  final Farm farm;

  bool get _catch => farm.rotationRule('farm')['noCatch'] != true;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('rotation.settings'))),
    body: PageBody(children: _settings(context)),
  );

  List<Widget> _settings(BuildContext context) {
    final sequence = farm.rotationSequence;
    final limits = farm.rotationLimits;
    final wanted = _planCrops(farm);
    final rule = farm.rotationRule('farm');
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
      if (sequence.isEmpty)
        section('rotation.limits', [
          for (final key in cropCatalog.keys)
            if (wanted.contains(key)) _limit(key, limits[key]),
        ]),
      section('rotation.economy', [
        Text(t('rotation.economy.hint')),
        for (final key in cropCatalog.keys)
          if (wanted.contains(key)) _economy(key),
      ]),
      section(
        'rotation.sequence',
        [
          _chips(
            [
              for (final key in cropCatalog.keys)
                if (groupOf(key) != CropGroup.fruit) key,
            ],
            sequence.contains,
            (key) => t(key),
            (key, on) => farm.setRotationPlan(
              sequence: [...sequence.where((k) => k != key), if (on) key],
            ),
          ),
        ],
        sequence.isEmpty
            ? t('rotation.sequence.none')
            : sequence.map((k) => t(k)).join(' → '),
      ),
      section('rotation.farm', [
        Text(t('rotation.missing')),
        _chips(
          Machine.values,
          _missing(farm).contains,
          (m) => t('rotation.machine.${m.name}'),
          (m, on) => farm.setRotationRule('farm', {
            'missing': [
              for (final x in _missing(farm))
                if (x != m) x.name,
              if (on) m.name,
            ],
          }),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t('rotation.catch')),
          value: _catch,
          onChanged: (v) =>
              farm.setRotationRule('farm', {'noCatch': v ? null : true}),
        ),
        _number('farm', 'manure', 'rotation.manure', rule['manure'] as num?),
      ]),
    ];
  }

  Widget _chips<T>(
    List<T> values,
    bool Function(T) selected,
    String Function(T) label,
    void Function(T, bool) set,
  ) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final v in values)
        FilterChip(
          label: Text(label(v)),
          selected: selected(v),
          onSelected: (on) => set(v, on),
        ),
    ],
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

  Widget _economy(String key) {
    final r = farm.rotationRule('crop:$key');
    Widget field(String name) => Expanded(
      child: _number('crop:$key', name, 'rotation.eco.$name', r[name] as num?),
    );
    final profit = farm.seesMoney ? _profitOf(farm, key) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gap,
        Text(profit == null ? t(key) : '${t(key)}: ${profit.round()} zł/ha'),
        Row(
          children: [
            field('yield'),
            if (farm.seesMoney) ...[const SizedBox(width: 8), field('price')],
          ],
        ),
        Row(
          children: [field('cost'), const SizedBox(width: 8), field('subsidy')],
        ),
        _number(
          'crop:$key',
          'seed',
          'rotation.eco.seed',
          (r['seed'] as num?) ?? seedRates[key],
        ),
      ],
    );
  }

  String _fieldSummary(String id) {
    final r = _parcelRule(farm, id);
    final banned = farm.rotationFields[id]?.banned ?? const <String>{};
    final parts = [
      if (r['fixed'] == true) t('rotation.field.fixed'),
      if (banned.isNotEmpty)
        t('rotation.field.without', {
          'list': banned.map((k) => t(k)).join(', '),
        }),
      if (r['group'] != null)
        t('rotation.field.group_is', {'name': r['group']!}),
      if (r['until'] != null)
        t('rotation.field.until_is', {'year': r['until']!}),
      for (final d in _diseasesOn(farm, id)) t('rotation.disease.${d.name}'),
    ];
    return parts.isEmpty ? t('rotation.field.any') : parts.join(' · ');
  }

  Widget _limit(String key, ({Ares? min, Ares? max})? limit) {
    Widget field(String label, Ares? value, void Function(Ares?) save) =>
        SizedBox(
          width: 90,
          child: TextFormField(
            key: ValueKey('$key.$label'),
            initialValue: value == null ? '' : formatHectares(value),
            keyboardType: decimalKeyboard,
            inputFormatters: decimalInput,
            decoration: InputDecoration(labelText: t(label)),
            onChanged: (text) => save(parseHectares(text)),
          ),
        );
    // the other value is read again, it may have been typed a moment ago
    return Row(
      children: [
        Expanded(child: Text(t(key))),
        field(
          'rotation.min',
          limit?.min,
          (v) => farm.setRotationLimit(key, v, farm.rotationLimits[key]?.max),
        ),
        const SizedBox(width: 8),
        field(
          'rotation.max',
          limit?.max,
          (v) => farm.setRotationLimit(key, farm.rotationLimits[key]?.min, v),
        ),
      ],
    );
  }
}

/// What the automatic rotation may do with one parcel, and what grew there.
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
      final rule = farm.rotationFields[parcel.id];
      final fixed = rule?.fixed ?? false;
      final banned = rule?.banned ?? <String>{};
      final stored = farm.rotationRule(id);
      final found = _diseasesOn(farm, parcel.id);
      final past = [
        for (final c in farm.crops)
          if (c.areaOn(parcel.id) > 0 && c.season <= farm.season) c,
      ]..sort((a, b) => b.season.compareTo(a.season));
      return Scaffold(
        appBar: AppBar(title: Text(parcel.number)),
        body: PageBody(
          children: [
            SwitchListTile(
              title: Text(t('rotation.field.fixed')),
              subtitle: Text(t('rotation.field.fixed.hint')),
              value: fixed,
              onChanged: (v) => farm.setRotationField(parcel.id, v, banned),
            ),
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
                      onSelected: (on) => farm.setRotationField(
                        parcel.id,
                        fixed,
                        {...banned.where((k) => k != key), if (on) key},
                      ),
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
            TextFormField(
              key: const ValueKey('group'),
              initialValue: '${stored['group'] ?? ''}',
              decoration: InputDecoration(labelText: t('rotation.field.group')),
              onChanged: (v) => farm.setRotationRule(id, {'group': v.trim()}),
            ),
            TextFormField(
              key: const ValueKey('until'),
              initialValue: '${stored['until'] ?? ''}',
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: t('rotation.field.until')),
              onChanged: (v) => farm.setRotationRule(id, {
                'until': v.trim().length == 4 ? int.tryParse(v.trim()) : null,
              }),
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
