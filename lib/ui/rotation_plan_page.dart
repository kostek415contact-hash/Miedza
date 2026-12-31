part of 'rotation_page.dart';

/// Settings of the automatic rotation and the plan which follows from them.
class RotationPlanPage extends StatelessWidget {
  const RotationPlanPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final (content, planned) = _content(context);
      return Scaffold(
        appBar: AppBar(title: Text(t('rotation.what'))),
        body: PageBody(children: content),
        bottomNavigationBar: FormFooter(
          label: farm.can('crop') && planned.isNotEmpty
              ? t('rotation.save')
              : null,
          onPressed: () => _save(context, planned),
        ),
      );
    },
  );

  Variant get _variant => Variant.values.byName(
    farm.rotationRule('farm')['variant'] as String? ?? Variant.habit.name,
  );

  bool get _catch => farm.rotationRule('farm')['noCatch'] != true;

  (List<Widget>, List<Crop>) _content(BuildContext context) {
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
        for (final f in year.value)
          _crop(year.key, f.parcel, f.key, area: f.area),
      for (final year in catches.entries)
        for (final p in parcels)
          if (year.value.contains(p.id))
            _crop(year.key, p, 'crops.mustard', kind: CropKind.catchCrop),
    ];
    final all = [...farm.crops, ...planned];
    final met = [
      for (final year in plan.keys)
        gaec7(year, all, cropKey, lineage: farm.lineage).met,
    ].every((x) => x);
    return (
      [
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
              final planned = [
                for (final f in plan[year]!)
                  if (f.parcel.id == p.id) f.key,
              ];
              return (
                key: key ?? _historyOf(farm, p.id)[year],
                text: _together(
                  planned.isEmpty ? _cropsIn(farm, p.id, year) : planned,
                ),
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
        if (parcels.isNotEmpty)
          Card(
            child: ListTile(
              leading: Icon(met ? Icons.check_circle : Icons.warning_amber),
              title: Text(
                t(met ? 'rotation.plan.met' : 'rotation.plan.not_met'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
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
      ],
      planned,
    );
  }

  /// A variant with its money and humus, picked by tapping.
  Widget _variantCard(BuildContext context, Variant v) {
    final scheme = Theme.of(context).colorScheme;
    var money = 0.0, humus = 0.0;
    var counted = 0, fields = 0;
    for (final year in _planOf(farm, v).values) {
      for (final f in year) {
        final ha = f.area / 100;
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

  Crop _crop(
    int year,
    Parcel p,
    String key, {
    CropKind kind = CropKind.main,
    Ares? area,
  }) => Crop(
    id: Store.newId(),
    name: t(key),
    season: year,
    kind: kind,
    eppo: cropCatalog[key] ?? '',
    parts: [CropPart(p.id, area ?? p.area)],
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
    final planned = [for (final f in fields) (f.key, f.area)];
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
          seed[f.key] = (seed[f.key] ?? 0) + rate * f.area / 100;
        }
        final y = r['yield'] as num?;
        if (y != null) {
          final need = needs(
            f.key,
            f.area,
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
          ListTile(
            leading: const Icon(Icons.call_split),
            title: Text(t('rotation.split')),
            onTap: () => Navigator.pop(context, '+'),
          ),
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
    if (chosen == '+') {
      if (!context.mounted) return;
      final split = await _askSplit(
        context,
        parcel,
        farm.rotationSplits[year]?[parcel.id] ?? _halves(parcel, pinned),
      );
      if (split != null) farm.setRotationSplit(year, parcel.id, split);
      return;
    }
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
                formatHectares(f.area),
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
