part of 'rotation_page.dart';

/// The three ways of choosing crops.
enum Variant { habit, profit, soil }

/// Money of a crop entered by the farmer, per hectare.
double? _profitOf(Farm farm, String key) {
  final r = farm.rotationRule('crop:$key');
  final y = r['yield'] as num?, price = r['price'] as num?;
  if (y == null || price == null) return null;
  final extra = ((r['subsidy'] as num?) ?? 0) - ((r['cost'] as num?) ?? 0);
  return (y * price + extra).toDouble();
}

Map<String, Object?> _parcelRule(Farm farm, String id) =>
    farm.rotationRule('parcel:$id');

Set<Disease> _diseasesOn(Farm farm, String id) => {
  for (final d in _parcelRule(farm, id)['diseases'] as List? ?? const [])
    Disease.values.byName('$d'),
};

bool _acid(Farm farm, String id) {
  final ids = farm.lineage(id);
  final test = farm.soilTests
      .where((x) => ids.contains(x.parcelId))
      .firstOrNull;
  final ph = double.tryParse(test?.ph.replaceAll(',', '.') ?? '');
  if (test == null || ph == null) return false;
  return const {
    LimeNeed.necessary,
    LimeNeed.needed,
  }.contains(limeNeed(ph, test.category));
}

Set<Machine> _missing(Farm farm) => {
  for (final m in farm.rotationRule('farm')['missing'] as List? ?? const [])
    Machine.values.byName('$m'),
};

/// Crops which can be proposed at all on this farm.
Set<String> _planCrops(Farm farm) {
  final wanted = {
    ..._wantedOn(farm),
    for (final e in farm.rotationLimits.entries)
      if (e.value.min != null) e.key,
  };
  for (final m in _missing(farm)) {
    wanted.removeAll(machineCrops[m]!);
  }
  return wanted;
}

typedef PlannedField = ({Parcel parcel, String key});

/// The plan of one variant for all parcels.
Map<int, List<PlannedField>> _planOf(Farm farm, Variant variant) {
  final season = farm.season;
  final parcels = farm.parcels;
  final fields = farm.rotationFields;
  final pins = farm.rotationPins;
  final wanted = _planCrops(farm);
  final breaks = _breaksOn(farm);
  final best = [for (final k in wanted) (_profitOf(farm, k) ?? 0).abs()]
      .fold(0.0, (a, b) => b > a ? b : a);
  final data = [
    for (final p in parcels)
      (
        id: p.id,
        area: p.area,
        history: _historyOf(farm, p.id),
        soil: _soilOf(farm, p.id),
      ),
  ];
  int? until(String id) => _parcelRule(farm, id)['until'] as int?;
  final plan = planGrouped(
    groups: {
      for (final p in parcels)
        p.id: '${_parcelRule(farm, p.id)['group'] ?? ''}',
    },
    parcels: data,
    plan: (merged, standsFor) {
      // a rule of any parcel of a group holds for the whole group
      Iterable<String> members(String head) =>
          standsFor.entries.where((e) => e.value == head).map((e) => e.key);
      return planRotation(
        season: season,
        years: farm.rotationYears,
        parcels: merged,
        wanted: wanted,
        breaks: breaks,
        sequence: farm.rotationSequence,
        limits: farm.rotationLimits,
        fixed: {
          for (final p in merged)
            if (members(p.id).any((id) => fields[id]?.fixed ?? false)) p.id,
        },
        banned: {
          for (final p in merged)
            p.id: {for (final id in members(p.id)) ...?fields[id]?.banned},
        },
        pins: {
          for (final y in pins.entries)
            y.key: {
              for (final e in y.value.entries)
                standsFor[e.key] ?? e.key: e.value,
            },
        },
        acid: {
          for (final p in merged)
            if (members(p.id).any((id) => _acid(farm, id))) p.id,
        },
        ownBreaks: {
          for (final p in merged)
            p.id: breaksFor(breaks, [
              for (final id in members(p.id)) ..._diseasesOn(farm, id),
            ]),
        },
        prefer: switch (variant) {
          Variant.habit => null,
          Variant.profit => (
            k,
          ) => best == 0 ? 0 : 60 * (_profitOf(farm, k) ?? 0) / best,
          Variant.soil => (k) => 25 * humusOf(k),
        },
      );
    },
  );
  return {
    for (final y in plan.entries)
      y.key: [
        for (final p in parcels)
          if (y.value[p.id] case final key?)
            // a lease which has ended is not planned
            if ((until(p.id) ?? y.key) >= y.key) (parcel: p, key: key),
      ],
  };
}

/// Settings of the automatic rotation and the plan which follows from them.
class RotationPlanPage extends StatelessWidget {
  const RotationPlanPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: Text(t('rotation.auto'))),
      body: PageBody(children: _content(context)),
    ),
  );

  Variant get _variant => Variant.values.byName(
    farm.rotationRule('farm')['variant'] as String? ?? Variant.habit.name,
  );

  bool get _catch => farm.rotationRule('farm')['noCatch'] != true;

  List<Widget> _content(BuildContext context) {
    final theme = Theme.of(context);
    final parcels = farm.parcels;
    final plan = _planOf(farm, _variant);
    final catches = <int, Set<String>>{
      if (_catch)
        for (final year in plan.keys)
          year: {
            for (final p in parcels)
              if (catchCropFits(
                _cropOn(plan, year, p.id),
                _cropOn(plan, year + 1, p.id),
              ))
                if (!farm.crops.any(
                  (c) =>
                      c.season == year &&
                      c.kind != CropKind.main &&
                      c.areaOn(p.id) > 0,
                ))
                  p.id,
          },
    };
    final planned = [
      for (final year in plan.entries)
        for (final f in year.value) _crop(year.key, f.parcel, f.key),
      for (final year in catches.entries)
        for (final p in parcels)
          if (year.value.contains(p.id))
            _crop(year.key, p, 'crops.mustard', CropKind.catchCrop),
    ];
    final all = [...farm.crops, ...planned];
    return [
      for (final v in Variant.values) _variantCard(context, v),
      Text(t('rotation.years')),
      const SizedBox(height: 6),
      SegmentedButton<int>(
        segments: [
          for (var n = 1; n <= 5; n++)
            ButtonSegment(value: n, label: Text('$n')),
        ],
        selected: {farm.rotationYears},
        onSelectionChanged: (v) => farm.setRotationPlan(years: v.single),
      ),
      gap,
      if (parcels.isEmpty)
        Text(t('rotation.no_parcels'))
      else
        _CropTable(
          years: plan.keys.toList(),
          parcels: parcels,
          cell: (year, p) {
            final key = plan[year]!
                .where((f) => f.parcel.id == p.id)
                .firstOrNull
                ?.key;
            final pinned = farm.rotationPins[year]?[p.id];
            return (
              key: key ?? _historyOf(farm, p.id)[year],
              marked: pinned != null,
              icon: pinned != null
                  ? Icons.push_pin
                  : (catches[year]?.contains(p.id) ?? false)
                  ? Icons.grass
                  : null,
              tap: () => _pin(context, year, p, pinned),
            );
          },
        ),
      Text(t('rotation.pin.hint'), style: theme.textTheme.bodySmall),
      if (catches.values.any((c) => c.isNotEmpty))
        Text(t('rotation.catch.legend'), style: theme.textTheme.bodySmall),
      gap,
      _fromData(context),
      for (final year in plan.keys)
        ..._season(context, year, plan[year]!, catches[year] ?? {}, all),
      Text(t('rotation.rough'), style: theme.textTheme.bodySmall),
      gap,
      _inputs(context, farm),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.map_outlined),
              label: Text(t('rotation.map')),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RotationMapPage(farm: farm, plan: plan),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text(t('rotation.pdf')),
              onPressed: () => _pdf(context, plan, catches),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        icon: const Icon(Icons.tune),
        label: Text(t('rotation.settings')),
        onPressed: () =>
            _open(context, farm, () => RotationSettingsPage(farm: farm)),
      ),
      gap,
      if (farm.can('crop'))
        FilledButton.icon(
          icon: const Icon(Icons.check),
          label: Text(t('rotation.save')),
          onPressed: planned.isEmpty ? null : () => _save(context, planned),
        ),
    ];
  }

  /// A variant with its money and humus, picked by tapping.
  Widget _variantCard(BuildContext context, Variant v) {
    final scheme = Theme.of(context).colorScheme;
    var money = 0.0, humus = 0.0;
    var counted = 0, fields = 0;
    for (final year in _planOf(farm, v).values) {
      for (final f in year) {
        final ha = f.parcel.area / 100;
        final profit = _profitOf(farm, f.key);
        fields++;
        humus += humusOf(f.key) * ha;
        if (profit != null) {
          money += profit * ha;
          counted++;
        }
      }
    }
    final chosen = v == _variant;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: chosen
            ? BorderSide(color: scheme.primary, width: 3)
            : BorderSide(color: scheme.outlineVariant),
      ),
      child: ListTile(
        title: Text(
          t('rotation.variant.${v.name}'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          farm.seesMoney
              ? t('rotation.compare', {
                  'money': fields > 0 && counted == fields
                      ? '${money.round()} zł'
                      : t('rotation.compare.no_prices'),
                  'humus': humus.toStringAsFixed(1),
                })
              : t('rotation.humus', {'value': humus.toStringAsFixed(1)}),
        ),
        trailing: chosen ? Icon(Icons.check, color: scheme.primary) : null,
        onTap: () => farm.setRotationRule('farm', {
          'variant': v == Variant.habit ? null : v.name,
        }),
      ),
    );
  }

  String? _cropOn(Map<int, List<PlannedField>> plan, int year, String parcel) =>
      plan[year]?.where((f) => f.parcel.id == parcel).firstOrNull?.key ??
      _historyOf(farm, parcel)[year];

  Crop _crop(int year, Parcel p, String key, [CropKind kind = CropKind.main]) =>
      Crop(
        id: Store.newId(),
        name: t(key),
        season: year,
        kind: kind,
        eppo: cropCatalog[key] ?? '',
        parts: [CropPart(p.id, p.area)],
      );

  Widget _fromData(BuildContext context) {
    final parcels = farm.parcels;
    final shares = habitualShares(farm.season, [
      for (final p in parcels) (area: p.area, history: _historyOf(farm, p.id)),
    ]).entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final kept = [
      for (final p in parcels)
        if (stays(farm.season, _historyOf(farm, p.id))) p.number,
    ];
    final acid = [
      for (final p in parcels)
        if (_acid(farm, p.id)) p.number,
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t('rotation.why'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (shares.isEmpty)
              Text(t('rotation.from_data.none'))
            else
              Text(
                t('rotation.from_data.shares', {
                  'list': shares
                      .map(
                        (e) =>
                            '${cropCatalog.containsKey(e.key) ? t(e.key) : e.key} '
                            '${(e.value * 100).round()}%',
                      )
                      .join(', '),
                }),
              ),
            Text(
              t('rotation.from_data.soil', {
                'count': parcels
                    .where((p) => _soilOf(farm, p.id) != null)
                    .length,
                'all': parcels.length,
              }),
            ),
            if (kept.isNotEmpty)
              Text(t('rotation.from_data.kept', {'numbers': kept.join(', ')})),
            if (acid.isNotEmpty)
              Text(t('rotation.lime', {'numbers': acid.join(', ')})),
          ],
        ),
      ),
    );
  }

  int _areaOf(List<Crop> crops, int year, String key) {
    var sum = 0;
    for (final c in crops) {
      if (c.season == year &&
          c.kind == CropKind.main &&
          cropKey(c.name) == key) {
        for (final p in c.parts) {
          sum += p.area;
        }
      }
    }
    return sum;
  }

  /// One planned season with what follows from it.
  List<Widget> _season(
    BuildContext context,
    int year,
    List<PlannedField> fields,
    Set<String> catches,
    List<Crop> all,
  ) {
    final theme = Theme.of(context);
    final planned = [for (final f in fields) (f.key, f.parcel.area)];
    final notes = <String>[];
    final warnings = <String>[];
    if (fields.isNotEmpty) {
      for (final e in farm.rotationLimits.entries) {
        final short = (e.value.min ?? 0) - _areaOf(all, year, e.key);
        if (farm.rotationSequence.isEmpty && short > 0) {
          warnings.add(
            t('rotation.short', {
              'crop': t(e.key),
              'area': formatHectares(short),
            }),
          );
        }
      }
      final when = crowded(planned);
      if (when != null) {
        warnings.add(t('rotation.crowded.${when.name}'));
      }
      var humus = 0.0;
      for (final (key, area) in planned) {
        humus += humusOf(key) * area / 100;
      }
      notes.add(t('rotation.humus', {'value': humus.toStringAsFixed(1)}));
      // seed and nutrients to buy
      final seed = <String, double>{};
      var n = 0.0, p = 0.0, k = 0.0, withYield = 0;
      for (final f in fields) {
        final r = farm.rotationRule('crop:${f.key}');
        final rate = (r['seed'] as num?)?.toDouble() ?? seedRates[f.key];
        if (rate != null) {
          seed[f.key] = (seed[f.key] ?? 0) + rate * f.parcel.area / 100;
        }
        final y = r['yield'] as num?;
        if (y != null) {
          final need = needs(
            f.key,
            f.parcel.area,
            y.toDouble(),
            _soilOf(farm, f.parcel.id),
          );
          n += need.$1;
          p += need.$2;
          k += need.$3;
          withYield++;
        }
      }
      notes.add(
        t('rotation.seed', {
          'list': seed.entries
              .map((e) => '${t(e.key)} ${e.value.round()} kg')
              .join(', '),
        }),
      );
      notes.add(
        withYield == fields.length
            ? t('rotation.npk', {
                'n': n.round(),
                'p': p.round(),
                'k': k.round(),
              })
            : t('rotation.npk.no_yield'),
      );
      final tonnes = farm.rotationRule('farm')['manure'] as num?;
      if (tonnes != null) {
        final give = manureOrder(planned, tonnes.toDouble());
        if (give.isNotEmpty) {
          notes.add(
            t('rotation.manure.to', {
              'list': give.entries
                  .map(
                    (e) =>
                        '${fields[e.key].parcel.number} '
                        '(${e.value.round()} t)',
                  )
                  .join(', '),
            }),
          );
        }
      }
      final schemes = [
        t('scheme.nutrientPlan'),
        if (catches.isNotEmpty) t('scheme.catchCrop'),
      ];
      notes.add(t('rotation.schemes', {'list': schemes.join(', ')}));
      // herbicides of the year before may limit what can follow
      for (final f in fields) {
        final used = {
          for (final x in farm.treatments)
            if (x.date.year == year - 1 &&
                farm.crops.any(
                  (c) => c.id == x.cropId && c.areaOn(f.parcel.id) > 0,
                ))
              for (final product in x.products)
                if (register
                        .byName(product.name)
                        ?.type
                        .toLowerCase()
                        .contains('herbicyd') ??
                    false)
                  product.name,
        };
        if (used.isNotEmpty) {
          warnings.add(
            t('rotation.herbicide', {
              'number': f.parcel.number,
              'list': used.join(', '),
            }),
          );
        }
      }
    }
    return [
      for (final w in warnings) _remark(context, '$year: $w'),
      Card(
        child: ExpansionTile(
          shape: const Border(),
          title: Text(t('season', {'year': year})),
          subtitle: Text(
            fields.isEmpty
                ? t('rotation.nothing')
                : t(
                    gaec7(year, all, cropKey, lineage: farm.lineage).met
                        ? 'rotation.plan.met'
                        : 'rotation.plan.not_met',
                  ),
          ),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          childrenPadding: const EdgeInsets.all(12),
          children: [
            for (final note in notes)
              Text(note, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    ];
  }

  /// Sets a crop by hand or gives the field back to the automatic choice.
  Future<void> _pin(
    BuildContext context,
    int year,
    Parcel parcel,
    String? pinned,
  ) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => ListView(
        children: [
          if (pinned != null)
            ListTile(
              leading: const Icon(Icons.auto_awesome),
              title: Text(t('rotation.unpin')),
              onTap: () => Navigator.pop(context, ''),
            ),
          for (final key in cropCatalog.keys)
            if (groupOf(key) != CropGroup.fruit)
              ListTile(
                title: Text(t(key)),
                selected: key == pinned,
                onTap: () => Navigator.pop(context, key),
              ),
        ],
      ),
    );
    if (chosen == null) return;
    farm.setRotationPin(year, parcel.id, chosen.isEmpty ? null : chosen);
  }

  Future<void> _pdf(
    BuildContext context,
    Map<int, List<PlannedField>> plan,
    Map<int, Set<String>> catches,
  ) => savePdf(
    context,
    name: 'plodozmian',
    title: t('rotation.title'),
    sections: [
      for (final y in plan.entries)
        (
          title: t('season', {'year': y.key}),
          header: [
            t('rotation.col.parcel'),
            'ha',
            t('rotation.col.crop'),
            t('rotation.col.catch'),
          ],
          rows: [
            for (final f in y.value)
              [
                f.parcel.number,
                formatHectares(f.parcel.area),
                t(f.key),
                (catches[y.key]?.contains(f.parcel.id) ?? false) ? '✓' : '',
              ],
          ],
        ),
    ],
  );

  Future<void> _save(BuildContext context, List<Crop> planned) async {
    final yes = await confirm(
      context,
      t('rotation.save'),
      t('rotation.save.question', {'count': planned.length}),
      t('rotation.add'),
    );
    if (!yes) return;
    for (final crop in planned) {
      farm.saveCrop(crop);
    }
  }
}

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

/// The parcels with outlines, coloured by the planned crop.
class RotationMapPage extends StatefulWidget {
  const RotationMapPage({super.key, required this.farm, required this.plan});

  final Farm farm;
  final Map<int, List<PlannedField>> plan;

  @override
  State<RotationMapPage> createState() => _RotationMapState();
}

class _RotationMapState extends State<RotationMapPage> {
  late int _year = widget.farm.season;

  @override
  Widget build(BuildContext context) {
    final crops = <String, String>{};
    for (final p in widget.farm.parcels) {
      final key =
          widget.plan[_year]
              ?.where((f) => f.parcel.id == p.id)
              .firstOrNull
              ?.key ??
          _historyOf(widget.farm, p.id)[_year];
      if (key != null) crops[p.id] = key;
    }
    final names = crops.values.toSet().toList()..sort();
    final shapes = [
      for (final p in widget.farm.parcels)
        if (p.outline.isNotEmpty)
          (
            number: p.number,
            rings: parseOutline(p.outline),
            colour: crops[p.id] == null
                ? Colors.grey
                : rotationColor(crops[p.id]!),
          ),
    ];
    final years = {
      widget.farm.season - 2,
      widget.farm.season - 1,
      ...widget.plan.keys,
    }.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: Text(t('rotation.map'))),
      body: PageBody(
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final y in years)
                ChoiceChip(
                  label: Text('$y'),
                  selected: y == _year,
                  onSelected: (_) => setState(() => _year = y),
                ),
            ],
          ),
          gap,
          if (shapes.isEmpty)
            Text(t('rotation.map.none'))
          else
            AspectRatio(
              aspectRatio: 1,
              child: CustomPaint(painter: _RotationPainter(shapes)),
            ),
          for (final key in names)
            ListTile(
              dense: true,
              leading: Icon(
                Icons.square,
                color: cropCatalog.containsKey(key)
                    ? rotationColor(key)
                    : Colors.grey,
              ),
              title: Text(cropCatalog.containsKey(key) ? t(key) : key),
            ),
        ],
      ),
    );
  }
}

typedef _Shape = ({String number, List<List<GeoPoint>> rings, Color colour});

class _RotationPainter extends CustomPainter {
  const _RotationPainter(this.shapes);

  final List<_Shape> shapes;

  @override
  void paint(Canvas canvas, Size size) {
    final points = [
      for (final s in shapes)
        for (final r in s.rings) ...r,
    ];
    if (points.isEmpty) return;
    var west = points.first.lon, east = west;
    var south = points.first.lat, north = south;
    for (final p in points) {
      if (p.lon < west) west = p.lon;
      if (p.lon > east) east = p.lon;
      if (p.lat < south) south = p.lat;
      if (p.lat > north) north = p.lat;
    }
    // in Poland a degree of longitude is about 0.62 of a degree of latitude
    final width = (east - west) * 0.62, height = north - south;
    final scale = size.shortestSide / (width > height ? width : height);
    Offset at(GeoPoint p) =>
        Offset((p.lon - west) * 0.62 * scale, (north - p.lat) * scale);
    for (final s in shapes) {
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final ring in s.rings) {
        path.addPolygon([for (final p in ring) at(p)], true);
      }
      canvas.drawPath(path, Paint()..color = s.colour.withValues(alpha: 0.6));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = s.colour,
      );
      final label = TextPainter(
        text: TextSpan(
          text: s.number,
          style: const TextStyle(color: Colors.black, fontSize: 12),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final centre = path.getBounds().center;
      label.paint(canvas, centre - Offset(label.width / 2, label.height / 2));
    }
  }

  @override
  bool shouldRepaint(_RotationPainter old) => true;
}
