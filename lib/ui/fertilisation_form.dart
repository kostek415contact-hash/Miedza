import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/autofill.dart';
import '../domain/fertiliser_catalog.dart';
import '../domain/field_work.dart';
import '../domain/hints.dart';
import '../domain/models.dart';
import '../domain/water_rules.dart';
import '../l10n/strings.dart';
import 'hint_boxes.dart';
import 'preset_bar.dart';
import 'stage.dart';
import 'widgets.dart';

String catalogName(CatalogFertiliser f) =>
    f.name.startsWith('fertiliser.') ? t(f.name) : f.name;

String _content(double v) => v == 0
    ? ''
    : v.toString().replaceAll(RegExp(r'\.0$'), '').replaceAll('.', ',');

/// "N 26 · SO3 32,5"
String composition(CatalogFertiliser f) => [
  if (f.n > 0) 'N ${_content(f.n)}',
  for (final e in f.others.entries) '${e.key.formula} ${_content(e.value)}',
].join(' · ');

class FertilisationForm extends StatefulWidget {
  const FertilisationForm({
    super.key,
    required this.farm,
    this.entry,
    this.cropId,
    this.date,
    this.name,
    this.dose,
  });

  final Farm farm;
  final Fertilisation? entry;
  final String? cropId;

  /// What a spoken sentence already said about a new entry.
  final DateTime? date;
  final String? name, dose;

  @override
  State<FertilisationForm> createState() => _FertilisationFormState();
}

class _FertilisationFormState extends State<FertilisationForm> {
  final _form = GlobalKey<FormState>();
  final _extra = ExpansibleController();
  late final e = widget.entry;
  late final List<Fertilisation> _known = widget.farm.fertilisations;
  late final List<Crop> _crops = [
    for (final c in widget.farm.crops)
      if (c.season == widget.farm.season || c.id == e?.cropId) c,
  ];
  late Crop? _crop = _crops
      .where((c) => c.id == (e?.cropId ?? widget.cropId))
      .firstOrNull;
  late DateTime _date = e?.date ?? widget.date ?? widget.farm.today;
  late DateTime? _ploughedOn = e?.ploughedOn;
  late FertiliserType _type = e?.type ?? FertiliserType.mineral;
  late final _name = TextEditingController(text: e?.name);
  late final _dose = TextEditingController(text: e?.dose);
  late final _nitrogen = TextEditingController(text: e?.content);
  late final _others = {
    for (final n in Nutrient.values)
      n: TextEditingController(text: e?.nutrients[n]),
  };
  late final _area = TextEditingController(
    text: formatHectares(e?.area ?? _crop?.area ?? 0),
  );

  /// Further crops of a new entry, saved one record each.
  final Set<String> _more = {};

  List<Crop> get _picked => [
    ?_crop,
    for (final c in _crops)
      if (c.id != _crop?.id && _more.contains(c.id)) c,
  ];

  /// The area fertilised: typed for one crop, whole crops for more.
  int? get _total => _picked.length > 1
      ? _picked.fold<int>(0, (sum, c) => sum + c.area)
      : parseHectares(_area.text);

  Map<String, Object?>? _preset() => _name.text.trim().isEmpty
      ? null
      : {
          'type': _type.name,
          'name': _name.text.trim(),
          'dose': _dose.text.trim(),
          'content': _nitrogen.text.trim(),
          'nutrients': {
            for (final x in _others.entries)
              if (x.value.text.trim().isNotEmpty)
                x.key.name: x.value.text.trim(),
          },
        };

  void _applyPreset(Map<String, Object?> data) => setState(() {
    _type = FertiliserType.values.asNameMap()[data['type']] ?? _type;
    _name.text = data['name'] as String? ?? '';
    _dose.text = data['dose'] as String? ?? '';
    _nitrogen.text = data['content'] as String? ?? '';
    final others = data['nutrients'] as Map? ?? const {};
    for (final n in Nutrient.values) {
      _others[n]!.text = others[n.name] as String? ?? '';
    }
  });

  @override
  void initState() {
    super.initState();
    if (e != null) return;
    if (widget.name case final name?) {
      _name.text = name;
      _nameChosen(name);
    }
    // what was said wins over the dose of the last time
    if (widget.dose case final dose?) _dose.text = dose;
  }

  @override
  void dispose() {
    for (final c in [_name, _dose, _nitrogen, _area, ..._others.values]) {
      c.dispose();
    }
    super.dispose();
  }

  /// From the last use of this name, otherwise from the catalogue.
  void _nameChosen(String name) {
    final last = _known.where((f) => f.name == name).firstOrNull;
    if (last != null) {
      setState(() {
        _type = last.type;
        _nitrogen.text = last.content;
        _dose.text = last.dose;
        for (final n in Nutrient.values) {
          _others[n]!.text = last.nutrients[n] ?? '';
        }
      });
      return;
    }
    final known = fertiliserCatalog
        .where((f) => catalogName(f) == name)
        .firstOrNull;
    if (known == null) return;
    setState(() {
      // a dose of another unit would be wrong
      if (known.type != _type) _dose.clear();
      _type = known.type;
      _nitrogen.text = _content(known.n);
      for (final n in Nutrient.values) {
        _others[n]!.text = _content(known.others[n] ?? 0);
      }
    });
  }

  /// A fertiliser of another type does not stay in the form.
  void _typeChosen(FertiliserType type) => setState(() {
    final name = _name.text.trim();
    final other =
        _known.any((f) => f.name == name && f.type != type) ||
        fertiliserCatalog.any((f) => catalogName(f) == name && f.type != type);
    _type = type;
    // the unit changes with the type
    _dose.clear();
    if (!other) return;
    _name.clear();
    _nitrogen.clear();
    for (final c in _others.values) {
      c.clear();
    }
  });

  Future<void> _browse() async {
    final chosen = await showDialog<CatalogFertiliser>(
      context: context,
      builder: (_) => _CatalogDialog(type: _type),
    );
    if (chosen == null) return;
    _name.text = catalogName(chosen);
    _nameChosen(_name.text);
  }

  /// Doses used before with this fertiliser first, then usual ones.
  List<String> get _doses => {
    ..._known
        .where((f) => f.name == _name.text.trim() && f.type == _type)
        .map((f) => f.dose)
        .take(3),
    ...commonDoses[_type]!,
  }.toList();

  String _numbers(Crop crop) {
    final numbers = {for (final p in widget.farm.allParcels) p.id: p.number};
    return crop.parts.map((p) => numbers[p.parcelId] ?? '?').join(', ');
  }

  Future<void> _save() async {
    // a mistake may sit under the folded fields
    if (!_form.currentState!.validate()) return _extra.expand();
    final crops = _picked;
    Fertilisation record(Crop crop, int area) => Fertilisation(
      id: e?.id ?? Store.newId(),
      cropId: crop.id,
      date: _date,
      area: area,
      cropArea: crop.area,
      cropName: crop.name,
      parcels: _numbers(crop),
      plotLabel: crop.plotLabel,
      name: _name.text.trim(),
      type: _type,
      dose: _dose.text.trim(),
      content: _nitrogen.text.trim(),
      nutrients: {
        for (final x in _others.entries)
          if (positive(x.value.text) != null) x.key: x.value.text.trim(),
      },
      ploughedOn: _type.natural ? _ploughedOn : null,
    );
    final records = crops.length == 1
        ? [record(_crop!, parseHectares(_area.text)!)]
        : [for (final c in crops) record(c, c.area)];
    final entry = records.first;
    // the periods concern nitrogen
    final period = entry.nitrogenPerHa > 0
        ? nitrogenPeriodWarning(
            _date,
            solid: entry.type == FertiliserType.naturalSolid,
            grass: const [
              'crops.grass',
              'crops.meadow',
              'crops.pasture',
              'crops.alfalfa',
              'crops.clover',
            ].any((k) => t(k) == entry.cropName),
          )
        : null;
    final warnings = [
      if (_date.isAfter(widget.farm.today)) t('fert.check.future'),
      if (period != null) t('fert.check.$period'),
    ];
    if (warnings.isNotEmpty) {
      final yes = await confirm(
        context,
        t('check.title'),
        warnings.join('\n\n'),
        t('check.save'),
      );
      if (!yes || !mounted) return;
    }
    records.forEach(widget.farm.saveFertilisation);
    if (e != null) return Navigator.pop(context);
    final farm = widget.farm;
    showSaved(
      context,
      title: '${t('work.fertilisation')} · ${entry.cropName}',
      lines: [
        savedWhen(_date, records.fold(0, (sum, x) => sum + x.area)),
        '${entry.name} · ${entry.dose} ${entry.type.unit}',
      ],
      undo: farm.mayRemove('fertilisation')
          ? () {
              for (final x in records) {
                farm.deleteFertilisation(x.id);
              }
            }
          : null,
    );
  }

  Future<void> _delete() async {
    final yes = await confirm(
      context,
      t('action.delete'),
      t('fert.confirm_delete'),
      t('action.delete'),
    );
    if (!yes || !mounted) return;
    widget.farm.deleteFertilisation(e!.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final dose = positive(_dose.text);
    final content = positive(_nitrogen.text) ?? 0;
    final area = _total;
    final perHa = dose == null ? null : _type.perHa(dose, content);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t(e == null ? 'fert.page' : 'fert.edit')),
      ),
      bottomNavigationBar: FormFooter(
        label: _crops.isNotEmpty && widget.farm.can('fertilisation')
            ? t('fert.save')
            : null,
        onPressed: _save,
      ),
      body: Form(
        key: _form,
        child: PageBody(
          children: [
            const WorkScene(Scene.spread),
            if (_crops.isEmpty)
              Text(t('treatment.no_crops'))
            else ...[
              CropPick(
                label: t('treatment.crop'),
                crops: _crops,
                selected: _crop?.id,
                name: (c) => [
                  c.plotLabel,
                  c.name,
                  '${formatHectares(c.area)} ha',
                ].where((s) => s.isNotEmpty).join(' · '),
                onPick: (id) => setState(() {
                  _crop = _crops.firstWhere((c) => c.id == id);
                  _more.clear();
                  _area.text = formatHectares(_crop!.area);
                }),
              ),
              gap,
              if (e == null && _crops.length > 1) ...[
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(t('multi.also')),
                    for (final c in _crops)
                      if (c.id != _crop?.id && _crop != null)
                        FilterChip(
                          label: Text(
                            '${c.name} · ${_numbers(c)} · '
                            '${formatHectares(c.area)} ha',
                          ),
                          selected: _more.contains(c.id),
                          onSelected: (on) => setState(
                            () => on ? _more.add(c.id) : _more.remove(c.id),
                          ),
                        ),
                  ],
                ),
                gap,
              ],
              PresetBar(
                farm: widget.farm,
                form: 'fertilisation',
                current: _preset,
                apply: _applyPreset,
              ),
              DateField(
                label: t('fert.date'),
                value: _date,
                clearable: false,
                onChanged: (d) => setState(() => _date = d!),
              ),
              gap,
              HintBoxes(
                farm: widget.farm,
                operation: fertiliserOperation,
                crops: _picked,
                date: _date,
              ),
              DropdownButtonFormField<FertiliserType>(
                // rebuilt when the name fills the type
                key: ValueKey(_type),
                initialValue: _type,
                isExpanded: true,
                decoration: InputDecoration(labelText: t('fert.type')),
                items: [
                  for (final x in FertiliserType.values)
                    DropdownMenuItem(
                      value: x,
                      child: Text(t('fert.type.${x.name}')),
                    ),
                ],
                onChanged: (v) => _typeChosen(v!),
              ),
              gap,
              SuggestField(
                // the suggestions depend on the type
                key: ValueKey('name ${_type.name}'),
                controller: _name,
                label: t('fert.name'),
                options: {
                  ...suggestions(
                    _known.where((f) => f.type == _type).map((f) => f.name),
                  ),
                  ...fertiliserCatalog
                      .where((f) => f.type == _type)
                      .map(catalogName),
                  // the ministry's list does not say the type
                  ...widget.farm.fertiliserRegister,
                }.toList(),
                onChanged: (v) => setState(() => _nameChosen(v)),
                validator: (v) =>
                    v!.trim().isEmpty ? t('error.required') : null,
              ),
              const SizedBox(height: 4),
              OutlinedButton.icon(
                onPressed: _browse,
                icon: const Icon(Icons.list),
                label: Text(t('fert.catalog')),
              ),
              gap,
              for (final part in [for (final c in _picked) ...c.parts])
                for (final parcel in widget.farm.allParcels.where(
                  (p) => p.id == part.parcelId,
                ))
                  for (final (key, args) in waterRules(
                    parcel,
                    _type,
                    perHa ?? 0,
                  ))
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.water_drop_outlined),
                        title: Text(t(key, args)),
                      ),
                    ),
              NumberStep(
                controller: _dose,
                label: t('fert.dose', {'unit': _type.unit}),
                onChanged: () => setState(() {}),
                validator: (v) =>
                    positive(v!) == null ? t('check.dose_value') : null,
              ),
              gap,
              Wrap(
                spacing: 8,
                children: [
                  for (final d in _doses)
                    ChoiceChip(
                      label: Text(d),
                      selected: _dose.text.trim() == d,
                      onSelected: (_) => setState(() => _dose.text = d),
                    ),
                ],
              ),
              gap,
              TextFormField(
                controller: _nitrogen,
                keyboardType: decimalKeyboard,
                inputFormatters: decimalInput,
                decoration: InputDecoration(
                  labelText: t('fert.content.${_type.name}'),
                ),
                onChanged: (_) => setState(() {}),
                validator: (v) =>
                    (v!.trim().isEmpty || positive(v) != null) &&
                        (positive(v) != null ||
                            _others.values.any((c) => positive(c.text) != null))
                    ? null
                    : t('fert.no_nutrient'),
              ),
              gap,
              if (_picked.length > 1)
                Text(
                  t('multi.area', {
                    'count': _picked.length,
                    'area': formatHectares(_total!),
                  }),
                )
              else
                TextFormField(
                  controller: _area,
                  keyboardType: decimalKeyboard,
                  inputFormatters: decimalInput,
                  decoration: InputDecoration(labelText: t('fert.area')),
                  onChanged: (_) => setState(() {}),
                  validator: (v) {
                    final a = parseHectares(v!);
                    if (a == null) return t('error.area');
                    return a > (_crop?.area ?? a)
                        ? t('treatment.area_too_big')
                        : null;
                  },
                ),
              gap,
              if (perHa != null) ...[
                Text(
                  t('fert.result', {
                    'perHa': formatAmount(perHa),
                    'total': area == null
                        ? '?'
                        : formatAmount(perHa * area / 100),
                  }),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final n in Nutrient.values)
                  if (positive(_others[n]!.text) case final c?)
                    Text(
                      '${n.formula}: ${formatAmount(_type.perHa(dose!, c))} kg/ha',
                    ),
                if (area != null)
                  Text(
                    t('fert.amount', {
                      'amount': formatAmount(dose! * area / 100),
                      'unit': _type.unit.split('/').first,
                    }),
                  ),
              ],
              gap,
              MoreData(
                controller: _extra,
                open: e != null,
                children: [
                  Text(t('fert.others.${_type.name}')),
                  for (var i = 0; i < Nutrient.values.length; i += 3)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          for (var j = i; j < i + 3; j++) ...[
                            if (j > i) const SizedBox(width: 8),
                            Expanded(
                              child: j >= Nutrient.values.length
                                  ? const SizedBox()
                                  : TextFormField(
                                      controller: _others[Nutrient.values[j]],
                                      keyboardType: decimalKeyboard,
                                      inputFormatters: decimalInput,
                                      decoration: InputDecoration(
                                        labelText: Nutrient.values[j].formula,
                                      ),
                                      onChanged: (_) => setState(() {}),
                                    ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    t('fert.check_label'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  gap,
                  if (_type.natural) ...[
                    gap,
                    DateField(
                      label: t('fert.ploughed_on'),
                      value: _ploughedOn,
                      onChanged: (d) => setState(() => _ploughedOn = d),
                    ),
                  ],
                  gap,
                ],
              ),
              if (e != null && widget.farm.mayRemove('fertilisation')) ...[
                gap,
                OutlinedButton(
                  onPressed: _delete,
                  child: Text(t('action.delete')),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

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
