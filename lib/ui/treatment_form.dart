import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/register_asset.dart';
import '../data/store.dart';
import '../domain/autofill.dart';
import '../domain/checks.dart';
import '../domain/hints.dart';
import '../domain/label_limits.dart';
import '../domain/models.dart';
import '../domain/register.dart';
import '../domain/treatment.dart';
import '../l10n/strings.dart';
import 'hint_boxes.dart';
import 'label_button.dart';
import 'mix_card.dart';
import 'pre_harvest_note.dart';
import 'preset_bar.dart';
import 'stage.dart';
import 'uses_page.dart';
import 'weather_fields.dart';
import 'widgets.dart';
import 'kit.dart';

const _units = ['l/ha', 'kg/ha', 'g/ha', 'ml/ha'];

class _Product {
  _Product([UsedProduct? p])
    : name = TextEditingController(text: p?.name),
      permit = TextEditingController(text: p?.permitNo),
      dose = TextEditingController(text: p?.dose),
      days = TextEditingController(text: p?.preHarvestDays?.toString()),
      unit = p?.unit ?? _units.first {
    limits = LabelLimits(
      maxDose: p?.labelMaxDose,
      doseUnit: p?.labelDoseUnit ?? '',
      maxCount: p?.maxPerSeason,
      intervalDays: p?.intervalDays,
    );
  }

  final TextEditingController name, permit, dose, days;
  String unit;

  /// From the label of this product for the chosen crop.
  late LabelLimits limits;

  /// Timing text of the chosen use, shown under the fields.
  String note = '';

  /// The interval filled in from the label, to be dropped when it no longer
  /// applies.
  String? autoDays;

  void forgetAutoDays() {
    if (days.text == autoDays) days.clear();
    autoDays = null;
    limits = const LabelLimits();
  }

  void dispose() {
    for (final c in [name, permit, dose, days]) {
      c.dispose();
    }
  }
}

class TreatmentForm extends StatefulWidget {
  const TreatmentForm({
    super.key,
    required this.farm,
    this.treatment,
    this.copyOf,
    this.cropId,
    this.date,
    this.product,
  });

  final Farm farm;
  final Treatment? treatment;

  /// A new treatment filled with the mix and reason of an earlier one.
  final Treatment? copyOf;

  /// Preselected crop for a new treatment.
  final String? cropId;

  /// What a spoken sentence already said about a new treatment.
  final DateTime? date;
  final UsedProduct? product;

  @override
  State<TreatmentForm> createState() => _TreatmentFormState();
}

class _TreatmentFormState extends State<TreatmentForm> {
  final _forms = List.generate(3, (_) => GlobalKey<FormState>());

  /// The step shown on a phone while a new treatment is added.
  var _step = 0;
  final _extra = ExpansibleController();
  late final old = widget.treatment;
  late final List<Treatment> _known = widget.farm.treatments;
  late final List<Crop> _crops = [
    for (final c in widget.farm.crops)
      if (c.id == old?.cropId || (c.season == widget.farm.season && !c.ended))
        c,
  ];
  late final Map<String, String> _numbers = {
    for (final p in widget.farm.allParcels) p.id: p.number,
  };

  /// The treatment the mix and reason come from.
  late final from = old ?? widget.copyOf;
  late String? _cropId =
      old?.cropId ??
      widget.cropId ??
      (_crops.length == 1 ? _crops.first.id : null);
  late DateTime _date = old?.date ?? widget.date ?? widget.farm.today;
  late final _time = TextEditingController(text: old?.time);
  late final _area = TextEditingController(
    text: old != null
        ? formatHectares(old!.area)
        : _crop == null
        ? ''
        : formatHectares(_crop!.area),
  );
  late final _bbch = TextEditingController(text: old?.bbch);
  late final _reason = TextEditingController(text: from?.reason);
  late final _temperature = TextEditingController(text: old?.temperature);
  late final _wind = TextEditingController(text: old?.wind);
  late final _weatherSource = TextEditingController(text: old?.weatherSource);
  late final List<_Product> _products = from == null
      ? [_Product(widget.product)]
      : [for (final p in from!.products) _Product(p)];

  Crop? get _crop => _crops.where((c) => c.id == _cropId).firstOrNull;

  /// Further crops of a new treatment, saved one record each.
  final Set<String> _more = {};

  /// Only the same plant: the label limits depend on it.
  List<Crop> get _same => [
    for (final c in _crops)
      if (c.id != _cropId && c.name == _crop?.name) c,
  ];

  List<Crop> get _picked => [
    ?_crop,
    for (final c in _same)
      if (_more.contains(c.id)) c,
  ];

  /// The area sprayed: typed for one crop, whole crops for more.
  int? get _total => _picked.length > 1
      ? _picked.fold<int>(0, (sum, c) => sum + c.area)
      : parseHectares(_area.text);

  Map<String, Object?>? _preset() {
    final products = [
      for (final p in _products)
        if (p.name.text.trim().isNotEmpty)
          UsedProduct(
            name: p.name.text.trim(),
            permitNo: p.permit.text.trim(),
            dose: p.dose.text.trim(),
            unit: p.unit,
          ).toJson(),
    ];
    return products.isEmpty
        ? null
        : {'products': products, 'reason': _reason.text.trim()};
  }

  void _applyPreset(Map<String, Object?> data) {
    final used = [
      for (final p in data['products'] as List? ?? const [])
        UsedProduct.fromJson((p as Map).cast<String, Object?>()),
    ];
    if (used.isEmpty) return;
    final old = [..._products];
    setState(() {
      _products
        ..clear()
        ..addAll([for (final p in used) _Product(p)]);
      _reason.text = data['reason'] as String? ?? '';
    });
    // the fields are still attached until the next frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final p in old) {
        p.dispose();
      }
    });
  }

  @override
  void dispose() {
    for (final c in [
      _time,
      _area,
      _bbch,
      _reason,
      _temperature,
      _wind,
      _weatherSource,
    ]) {
      c.dispose();
    }
    for (final p in _products) {
      p.dispose();
    }
    super.dispose();
  }

  String _cropLabel(Crop c) => [
    c.plotLabel,
    c.name,
    c.parts.map((p) => _numbers[p.parcelId] ?? '?').join(', '),
  ].where((s) => s.isNotEmpty).join(' · ');

  /// Of the first parcel of the crop that has one.
  String _cadastralId() {
    // older entries may hold the precinct only, so the number is added
    final ids = {
      for (final p in widget.farm.allParcels)
        p.id: completeCadastralId(p.cadastralId, p.number),
    };
    for (final part in _crop?.parts ?? const <CropPart>[]) {
      final id = ids[part.parcelId] ?? '';
      if (numberFromCadastralId(id) != null) return id;
    }
    return '';
  }

  /// Fills permit, unit, dose and interval from the last use of the product.
  void _productChosen(_Product row, String name) {
    row.forgetAutoDays();
    final last = _known
        .expand((x) => x.products)
        .where((p) => p.name == name.trim())
        .firstOrNull;
    if (last == null) {
      final known = register.byName(name);
      setState(() {
        row.note = '';
        if (known != null) row.permit.text = known.permitNo;
      });
      return;
    }
    setState(() {
      row.permit.text = last.permitNo;
      row.dose.text = last.dose;
      row.days.text = last.preHarvestDays?.toString() ?? '';
      row.unit = last.unit;
      // limits depend on the crop, so they come from the label again
    });
  }

  /// Puts an earlier product into the first empty row, or a new one.
  void _addRecent(UsedProduct p) => setState(() {
    final row = _products.where((r) => r.name.text.trim().isEmpty).firstOrNull;
    if (row == null) {
      _products.add(_Product(p));
    } else {
      row.name.text = p.name;
      _productChosen(row, p.name);
    }
  });

  /// Lets the user pick a registered use on the chosen crop.
  Future<void> _browse(_Product? row) async {
    final known = row == null ? null : register.byName(row.name.text);
    final use = await Navigator.push<RegisterUse>(
      context,
      MaterialPageRoute<RegisterUse>(
        builder: (_) => UsesPage(crop: _crop!.name, product: known),
      ),
    );
    if (use == null || !mounted) return;
    var target =
        row ?? _products.where((r) => r.name.text.trim().isEmpty).firstOrNull;
    setState(() {
      if (target == null) _products.add(target = _Product());
      final p = target!;
      p.forgetAutoDays();
      p.name.text = use.product.name;
      p.permit.text = use.product.permitNo;
      p.note = use.timing;
      final max = use.maxDose;
      if (max != null) {
        p.dose.text = '${max.value}'.replaceAll('.', ',');
        p.unit = max.unit;
      }
      if (_reason.text.trim().isEmpty) _reason.text = use.pest;
    });
  }

  Future<void> _save() async {
    // a mistake may sit under the folded fields
    if (firstWrongStep(_forms) case final wrong?) {
      setState(() => _step = wrong);
      if (wrong == 2) _extra.expand();
      return;
    }
    final crop = _crop!;
    final crops = _picked;
    if (crops.any((c) => afterEnd(c, _date))) return;
    Treatment record(Crop crop, int area) => Treatment(
      id: old?.id ?? Store.newId(),
      cropId: crop.id,
      date: _date,
      area: area,
      products: [
        for (final p in _products)
          UsedProduct(
            name: p.name.text.trim(),
            permitNo: p.permit.text.trim(),
            dose: p.dose.text.trim(),
            unit: p.unit,
            preHarvestDays: int.tryParse(p.days.text),
            labelMaxDose: p.limits.maxDose,
            labelDoseUnit: p.limits.doseUnit,
            maxPerSeason: p.limits.maxCount,
            intervalDays: p.limits.intervalDays,
          ),
      ],
      cropName: crop.name,
      parcels: crop.parts.map((p) => _numbers[p.parcelId] ?? '?').join(', '),
      plotLabel: crop.plotLabel,
      eppo: crop.eppo,
      time: normalizeTime(_time.text)!,
      bbch: _bbch.text.trim(),
      reason: _reason.text.trim(),
      temperature: _temperature.text.trim(),
      wind: _wind.text.trim(),
      weatherSource: _weatherSource.text,
    );
    final records = crops.length == 1
        ? [record(crop, parseHectares(_area.text)!)]
        : [for (final c in crops) record(c, c.area)];
    // the same remark for several crops is said once
    final warnings = {
      for (final x in records)
        for (final w in treatmentWarnings(
          x,
          _known,
          today: widget.farm.today,
          register: register,
        ))
          '• ${t(w.key, w.args)}',
      // the plant flowers: bees are on it
      if (_bbch.text.trim().startsWith('6')) '• ${t('check.bees')}',
    };
    if (warnings.isNotEmpty) {
      final yes = await confirm(
        context,
        t('check.title'),
        warnings.join('\n'),
        t('check.save'),
      );
      if (!yes || !mounted) return;
    }
    records.forEach(widget.farm.saveTreatment);
    if (old != null) return Navigator.pop(context);
    final farm = widget.farm;
    showSaved(
      context,
      title: '${t('work.spray')} · ${crop.name}',
      lines: [
        savedWhen(_date, records.fold(0, (sum, x) => sum + x.area)),
        records.first.products.map((p) => p.name).join(', '),
      ],
      undo: farm.mayRemove('treatment')
          ? () {
              for (final x in records) {
                farm.deleteTreatment(x.id);
              }
            }
          : null,
    );
  }

  Future<void> _delete() async {
    final yes = await confirm(
      context,
      t('action.delete'),
      t('treatment.confirm_delete'),
      t('action.delete'),
    );
    if (!yes || !mounted) return;
    widget.farm.deleteTreatment(old!.id);
    Navigator.pop(context);
  }

  String? _required(String? v) =>
      v!.trim().isEmpty ? t('error.required') : null;

  Widget _padded(Widget child) =>
      Padding(padding: const EdgeInsets.only(bottom: 12), child: child);

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
    FormFieldValidator<String>? check,
  }) => _padded(
    TextFormField(
      controller: controller,
      keyboardType: keyboard,
      inputFormatters: formatters,
      autocorrect: false,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: t(label),
        errorMaxLines: 2,
        // one tap for the hour of now; never filled in by itself
        suffixIcon: label == 'treatment.time'
            ? TextButton(
                onPressed: () => controller.text = timeNow(),
                child: Text(t('time.now')),
              )
            : null,
      ),
      validator: check,
    ),
  );

  /// Shortcuts that fill the form with one tap.
  Widget _chips(String label, List<(String, VoidCallback)> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    return _padded(
      Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(t(label)),
          for (final (text, tap) in items)
            ActionChip(label: Text(text), onPressed: tap),
        ],
      ),
    );
  }

  Widget _productCard(int i) {
    final p = _products[i];
    return Card(
      key: ObjectKey(p),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _padded(
              SuggestField(
                controller: p.name,
                label: t('treatment.product'),
                options: suggestions(
                  _known.expand((x) => x.products).map((x) => x.name),
                ),
                search: register.search,
                onChanged: (v) => _productChosen(p, v),
                validator: (v) {
                  final name = v!.trim().toLowerCase();
                  if (name.isEmpty) return t('error.required');
                  return _products
                          .take(i)
                          .any((o) => o.name.text.trim().toLowerCase() == name)
                      ? t('check.product_twice')
                      : null;
                },
              ),
            ),
            _field(p.permit, 'treatment.permit'),
            if (register.byName(p.name.text) case final known?)
              LabelButton(key: ValueKey(known.permitNo), product: known),
            if (_crop != null && register.byName(p.name.text) != null)
              _padded(
                TextButton(
                  onPressed: () => _browse(p),
                  child: Text(t('uses.of_product')),
                ),
              ),
            _padded(
              NumberStep(
                controller: p.dose,
                label: t('treatment.dose'),
                validator: (v) =>
                    (parseDose(v!) ?? 0) > 0 ? null : t('check.dose_value'),
              ),
            ),
            _padded(
              DropdownButtonFormField<String>(
                key: ValueKey(p.unit),
                initialValue: p.unit,
                decoration: InputDecoration(labelText: t('treatment.unit')),
                items: [
                  for (final u in _units)
                    DropdownMenuItem(value: u, child: Text(u)),
                ],
                onChanged: (v) => setState(() => p.unit = v!),
              ),
            ),
            _field(
              p.days,
              'treatment.pre_harvest',
              keyboard: TextInputType.number,
              formatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            if (old == null && _crop != null)
              if (register.byName(p.name.text) case final known?)
                PreHarvestNote(
                  key: ValueKey('${known.permitNo} ${_crop!.name}'),
                  product: known,
                  crop: _crop!.name,
                  onDays: (days) {
                    if (p.days.text.isEmpty) {
                      p.days.text = p.autoDays = '$days';
                    }
                  },
                  onLimits: (limits) => p.limits = limits,
                ),
            if (p.note.isNotEmpty) _padded(Text(p.note)),
            if (_products.length > 1)
              TextButton(
                onPressed: () => setState(() => _products.removeAt(i)),
                child: Text(t('treatment.remove_product')),
              ),
          ],
        ),
      ),
    );
  }

  /// The calculator, once there is an area and a product with a dose.
  Widget _mix() => ListenableBuilder(
    listenable: Listenable.merge([
      _area,
      for (final p in _products) ...[p.name, p.dose],
    ]),
    builder: (context, _) {
      final area = _total;
      final products = [
        for (final p in _products)
          if (parseDose(p.dose.text) case final dose? when dose > 0)
            (name: p.name.text.trim(), dose: dose, unit: p.unit),
      ];
      return area == null || products.isEmpty
          ? const SizedBox.shrink()
          : _padded(MixCard(farm: widget.farm, area: area, products: products));
    },
  );

  @override
  Widget build(BuildContext context) {
    final stepped = old == null && inSteps(context);
    final last = !stepped || _step == 2;
    return PopScope(
      canPop: !stepped || _step == 0,
      onPopInvokedWithResult: (done, _) {
        if (!done) setState(() => _step--);
      },
      child: Scaffold(
        appBar: AppBar(
          actions: const [TourButton('spray')],
          automaticallyImplyLeading: false,
          title: Text(t(old == null ? 'treatment.page' : 'treatment.edit')),
        ),
        bottomNavigationBar: FormFooter(
          label: !last
              ? t('form.next')
              : widget.farm.can('treatment')
              ? t('treatment.save')
              : null,
          onBack: stepped && _step > 0 ? () => setState(() => _step--) : null,
          onPressed: last
              ? _save
              : () {
                  if (_forms[_step].currentState!.validate()) {
                    setState(() => _step++);
                  }
                },
        ),

        body: PageBody(
          children: [
            if (stepped) StepBar(current: _step, count: 3),
            StepPane(
              form: _forms[0],
              visible: !stepped || _step == 0,
              children: [
                const WorkScene(Scene.spray),
                if (_crops.isEmpty) _padded(Text(t('treatment.no_crops'))),
                TourMark(
                  'spray.crop',
                  child: _padded(
                    CropPick(
                      label: t('treatment.crop'),
                      crops: _crops,
                      selected: _cropId,
                      name: _cropLabel,
                      onPick: (v) => setState(() {
                        _cropId = v;
                        _more.clear();
                        for (final p in _products) {
                          p.forgetAutoDays();
                        }
                        _area.text = formatHectares(_crop!.area);
                      }),
                    ),
                  ),
                ),
                if (old == null && _same.isNotEmpty) ...[
                  _padded(
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(t('multi.also')),
                        for (final c in _same)
                          FilterChip(
                            label: Text(_cropLabel(c)),
                            selected: _more.contains(c.id),
                            onSelected: (on) => setState(
                              () => on ? _more.add(c.id) : _more.remove(c.id),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            StepPane(
              form: _forms[1],
              visible: !stepped || _step == 1,
              children: [
                PresetBar(
                  farm: widget.farm,
                  form: 'treatment',
                  current: _preset,
                  apply: _applyPreset,
                ),
                _chips('treatment.recent', [
                  for (final p in recentProducts(_known))
                    (p.name, () => _addRecent(p)),
                ]),
                if (_crop != null && register.uses.isNotEmpty)
                  _padded(
                    OutlinedButton(
                      onPressed: () => _browse(null),
                      child: Text(t('uses.for_crop')),
                    ),
                  ),
                for (var i = 0; i < _products.length; i++)
                  i == 0
                      ? TourMark('spray.product', child: _productCard(i))
                      : _productCard(i),
                OutlinedButton(
                  onPressed: () => setState(() => _products.add(_Product())),
                  child: Text(t('treatment.add_product')),
                ),
              ],
            ),
            StepPane(
              form: _forms[2],
              visible: !stepped || _step == 2,
              children: [
                gap,
                TourMark(
                  'spray.date',
                  child: _padded(
                    DateField(
                      label: t('treatment.date'),
                      value: _date,
                      clearable: false,
                      error: _picked.any((c) => afterEnd(c, _date))
                          ? t('check.after_end')
                          : null,
                      onChanged: (d) => setState(() => _date = d!),
                    ),
                  ),
                ),
                _padded(
                  HintBoxes(
                    farm: widget.farm,
                    operation: sprayOperation,
                    crops: _picked,
                    date: _date,
                  ),
                ),
                if (_picked.length > 1)
                  _padded(
                    Text(
                      t('multi.area', {
                        'count': _picked.length,
                        'area': formatHectares(_total!),
                      }),
                    ),
                  )
                else
                  _field(
                    _area,
                    'parcel.area',
                    keyboard: decimalKeyboard,
                    formatters: decimalInput,
                    check: (v) {
                      final area = parseHectares(v!);
                      if (area == null) return t('error.area');
                      return _crop != null && area > _crop!.area
                          ? t('treatment.area_too_big')
                          : null;
                    },
                  ),
                _mix(),
                _chips('treatment.reasons', [
                  for (final r in {
                    ...suggestions(_known.map((x) => x.reason)).take(4),
                    t('reason.weeds'),
                    t('reason.fungi'),
                    t('reason.pests'),
                    t('reason.lodging'),
                  })
                    (r, () => _reason.text = r),
                ]),
                _padded(
                  SuggestField(
                    controller: _reason,
                    label: t('treatment.reason'),
                    options: suggestions(_known.map((x) => x.reason)),
                    validator: _required,
                  ),
                ),
                MoreData(
                  controller: _extra,
                  open: old != null,
                  children: [
                    _field(
                      _time,
                      'treatment.time',
                      keyboard: TextInputType.datetime,
                      check: (v) =>
                          normalizeTime(v!) == null ? t('check.time') : null,
                    ),
                    WeatherFields(
                      key: ValueKey('$_cropId'),
                      temperature: _temperature,
                      wind: _wind,
                      source: _weatherSource,
                      cadastralId: _cadastralId(),
                      today: _date == widget.farm.today,
                    ),
                    _field(
                      _bbch,
                      'treatment.bbch',
                      keyboard: TextInputType.datetime,
                      check: (v) => isBbch(v!) ? null : t('check.bbch'),
                    ),
                  ],
                ),
                if (old != null) ...[
                  gap,
                  OutlinedButton(
                    onPressed: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            TreatmentForm(farm: widget.farm, copyOf: old),
                      ),
                    ),
                    child: Text(t('treatment.repeat')),
                  ),
                  gap,
                  if (widget.farm.mayRemove('treatment'))
                    OutlinedButton(
                      onPressed: _delete,
                      child: Text(t('action.delete')),
                    ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
