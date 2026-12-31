import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/registers/register_asset.dart';
import '../../data/core/store.dart';
import '../../domain/records/autofill.dart';
import '../../domain/office/checks.dart';
import '../../domain/fields/crop_catalog.dart';
import '../../domain/records/field_work.dart';
import '../../domain/records/material_dose.dart';
import '../../domain/records/mix.dart';
import '../../domain/records/other_use.dart';
import '../../domain/records/register.dart';
import '../../l10n/strings.dart';
import '../common/label_button.dart';
import 'uses_page.dart';
import '../common/widgets.dart';
import '../common/stage.dart';

/// The treated-object unit as the user reads it.
String sizeUnitName(String unit) => unit == 'seeds' ? t('use.seeds') : unit;

/// Seed treatment, or a treatment of a storage room or greenhouse.
class OtherUseForm extends StatefulWidget {
  const OtherUseForm({super.key, required this.farm, this.use});

  final Farm farm;
  final OtherUse? use;

  @override
  State<OtherUseForm> createState() => _OtherUseFormState();
}

class _OtherUseFormState extends State<OtherUseForm> {
  final _form = GlobalKey<FormState>();
  late final old = widget.use;
  late final List<OtherUse> _known = widget.farm.otherUses;
  late UseKind _kind = old?.kind ?? UseKind.seed;
  late DateTime _date = old?.date ?? widget.farm.today;
  late String _quantityUnit = old?.quantityUnit ?? quantityUnits.first;
  late String _sizeUnit = old?.sizeUnit ?? _kind.sizeUnits.first;
  late final _name = TextEditingController(text: old?.name);
  late final _permit = TextEditingController(text: old?.permitNo);
  late final _quantity = TextEditingController(text: old?.quantity);
  late final _size = TextEditingController(text: old?.size);
  late final _place = TextEditingController(text: old?.place);
  late final _time = TextEditingController(text: old?.time);
  late final _crop = TextEditingController(text: old?.crop);
  late final _eppo = TextEditingController(text: old?.eppo);
  late final _bbch = TextEditingController(text: old?.bbch);
  late final _method = TextEditingController(text: old?.method);
  late final _reason = TextEditingController(text: old?.reason);

  late final _dose = TextEditingController();

  /// Kilograms treated at once.
  late final _batch = TextEditingController(text: '100');

  /// The unit of the dose typed or taken from the register.
  late DoseRate _rate = standardRates(_kind).first;

  /// Water to add, from the chosen registered use.
  ({double from, double to})? _water;

  /// The quantity filled in by the calculator; a value typed by hand stays.
  String? _autoQuantity;

  /// Fills the quantity from the dose and the size of the object.
  void _calculate() {
    final dose = positive(_dose.text), size = positive(_size.text);
    final need = dose == null || size == null
        ? null
        : _rate.withValue(dose).needed(size, _sizeUnit);
    if (_quantity.text.isNotEmpty && _quantity.text != _autoQuantity) return;
    setState(() {
      _quantity.text = _autoQuantity = need == null
          ? ''
          : formatRate(need.value);
      if (need != null) _quantityUnit = need.unit;
    });
  }

  void _setDose(DoseRate rate) {
    _rate = rate;
    _dose.text = formatRate(rate.value);
    _calculate();
  }

  /// Lets the user pick a product from the register.
  Future<void> _browse() async {
    final all = materialUses(register.uses, _kind);
    final crop = _crop.text.trim();
    final ofCrop = [
      for (final (u, _) in all)
        if (crop.isNotEmpty && u.covers(crop)) u,
    ];
    final use = await Navigator.push<RegisterUse>(
      context,
      MaterialPageRoute<RegisterUse>(
        builder: (_) => UsesPage.list(
          title: t('use.base.${_kind.name}'),
          only: ofCrop.isEmpty ? [for (final (u, _) in all) u] : ofCrop,
        ),
      ),
    );
    if (use == null || !mounted) return;
    setState(() {
      _name.text = use.product.name;
      _permit.text = use.product.permitNo;
      if (_reason.text.trim().isEmpty) _reason.text = use.pest;
      _water = waterAddition(use.dose);
    });
    _setDose(all.firstWhere((e) => identical(e.$1, use)).$2);
  }

  /// Takes permit and dose from the last record of the product.
  void _lastUse(String name) {
    final last = _known
        .where((x) => x.name == name && x.kind == _kind)
        .firstOrNull;
    if (last == null) {
      _nameChosen(name);
      return;
    }
    setState(() {
      _name.text = last.name;
      _permit.text = last.permitNo;
      _water = null;
    });
    final rate = last.rate;
    if (rate == null || last.sizeUnit == 'seeds') return;
    final per = _kind == UseKind.seed && last.sizeUnit == 'kg' ? 100.0 : 1.0;
    _setDose(
      DoseRate(
        rate * per,
        last.quantityUnit,
        last.sizeUnit == 't' ? 1000 : per,
        last.sizeUnit == 't' ? 'kg' : last.sizeUnit,
      ),
    );
  }

  @override
  void dispose() {
    _dose.dispose();
    _batch.dispose();
    for (final c in [
      _name,
      _permit,
      _quantity,
      _size,
      _place,
      _time,
      _crop,
      _eppo,
      _bbch,
      _method,
      _reason,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _nameChosen(String name) {
    final known = register.byName(name);
    setState(() {
      if (known != null) _permit.text = known.permitNo;
    });
  }

  void _cropChosen(String crop) {
    for (final e in cropCatalog.entries) {
      if (t(e.key) == crop.trim() && e.value.isNotEmpty) _eppo.text = e.value;
    }
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final enclosed = _kind == UseKind.enclosed;
    widget.farm.saveOtherUse(
      OtherUse(
        id: old?.id ?? Store.newId(),
        kind: _kind,
        date: _date,
        name: _name.text.trim(),
        permitNo: _permit.text.trim(),
        quantity: _quantity.text.trim(),
        quantityUnit: _quantityUnit,
        size: _size.text.trim(),
        sizeUnit: _sizeUnit,
        place: _place.text.trim(),
        time: normalizeTime(_time.text)!,
        crop: _crop.text.trim(),
        eppo: _eppo.text.trim().toUpperCase(),
        bbch: enclosed ? _bbch.text.trim() : '',
        method: enclosed ? _method.text.trim() : '',
        reason: _reason.text.trim(),
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final yes = await confirm(
      context,
      t('action.delete'),
      t('treatment.confirm_delete'),
      t('action.delete'),
    );
    if (!yes || !mounted) return;
    widget.farm.deleteOtherUse(old!.id);
    Navigator.pop(context);
  }

  /// Litres of water for [size] when the label gives [millilitres] per dose.
  double _litres(double millilitres, double size) =>
      millilitres * (_sizeUnit == 't' ? size * 1000 : size) / _rate.per / 1000;

  /// How to treat the material in portions: product and water for each.
  List<Widget> _batches() {
    final size = positive(_size.text);
    if (_kind != UseKind.seed || size == null || _sizeUnit == 'seeds') {
      return const [];
    }
    final total = _sizeUnit == 't' ? size * 1000 : size;
    final batch = positive(_batch.text);
    final quantity = positive(_quantity.text);
    String portion(double kg) {
      final parts = [
        if (quantity != null) _amountText(quantity * kg / total, _quantityUnit),
        if (_water case final w? when _rate.base == 'kg')
          t('use.batch_water', {
            'from': formatRate(w.from * kg / _rate.per / 1000),
            'to': formatRate(w.to * kg / _rate.per / 1000),
          }),
      ];
      return '${formatRate(kg)} kg: ${parts.join(' + ')}';
    }

    final fills = batch == null ? null : tankFills(total, batch);
    return [
      _field(
        _batch,
        'use.batch',
        keyboard: decimalKeyboard,
        formatters: decimalInput,
        onChanged: (_) => setState(() {}),
      ),
      if (fills != null && (quantity != null || _water != null))
        _padded(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (fills.full > 0)
                Text(
                  t('use.batches', {
                    'count': fills.full,
                    'portion': portion(batch!),
                  }),
                ),
              if (fills.rest > 0)
                Text(t('use.batch_last', {'portion': portion(fills.rest)})),
            ],
          ),
        ),
    ];
  }

  /// Small parts of litres and kilograms read better in ml and g.
  String _amountText(double value, String unit) {
    if (value < 1 && unit == 'l') return '${formatRate(value * 1000)} ml';
    if (value < 1 && unit == 'kg') return '${formatRate(value * 1000)} g';
    return '${formatRate(value)} $unit';
  }

  String? _required(String? v) =>
      v!.trim().isEmpty ? t('error.required') : null;

  String? _number(String? v) =>
      positive(v!) == null ? t('check.dose_value') : null;

  Widget _padded(Widget child) =>
      Padding(padding: const EdgeInsets.only(bottom: 12), child: child);

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
    FormFieldValidator<String>? check,
    ValueChanged<String>? onChanged,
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
      onChanged: onChanged,
    ),
  );

  Widget _amount(
    TextEditingController controller,
    String label,
    List<String> units,
    String unit,
    ValueChanged<String> onUnit,
  ) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        flex: 2,
        child: _field(
          controller,
          label,
          keyboard: decimalKeyboard,
          formatters: decimalInput,
          check: _number,
          onChanged: (_) {
            if (controller == _size) _calculate();
            setState(() {});
          },
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: DropdownButtonFormField<String>(
          key: ValueKey('$label $unit'),
          initialValue: unit,
          isExpanded: true,
          decoration: InputDecoration(labelText: t('treatment.unit')),
          items: [
            for (final u in units)
              DropdownMenuItem(value: u, child: Text(sizeUnitName(u))),
          ],
          onChanged: (v) => setState(() => onUnit(v!)),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final enclosed = _kind == UseKind.enclosed;
    final q = positive(_quantity.text), s = positive(_size.text);
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('use.title')),
      ),
      body: Form(
        key: _form,
        child: PageBody(
          children: [
            _padded(
              SegmentedButton<UseKind>(
                segments: [
                  for (final k in UseKind.values.reversed)
                    ButtonSegment(
                      value: k,
                      label: Text(t('use.kind.${k.name}')),
                    ),
                ],
                selected: {_kind},
                onSelectionChanged: (v) => setState(() {
                  _kind = v.single;
                  _sizeUnit = _kind.sizeUnits.first;
                  _rate = standardRates(_kind).first;
                  _dose.clear();
                  _water = null;
                }),
              ),
            ),
            if (_known.any((x) => x.kind == _kind))
              _padded(
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(t('treatment.recent')),
                    for (final name in {
                      for (final x in _known)
                        if (x.kind == _kind) x.name,
                    }.take(5))
                      ActionChip(
                        label: Text(name),
                        onPressed: () => _lastUse(name),
                      ),
                  ],
                ),
              ),
            if (register.uses.isNotEmpty)
              _padded(
                OutlinedButton(
                  onPressed: _browse,
                  child: Text(t('use.base.${_kind.name}')),
                ),
              ),
            _padded(
              SuggestField(
                controller: _name,
                label: t('treatment.product'),
                options: suggestions(_known.map((x) => x.name)),
                search: register.search,
                onChanged: _nameChosen,
                validator: _required,
              ),
            ),
            _field(_permit, 'treatment.permit'),
            if (register.byName(_name.text) case final known?)
              LabelButton(key: ValueKey(known.permitNo), product: known),
            _padded(
              DateField(
                label: t('treatment.date'),
                value: _date,
                clearable: false,
                onChanged: (d) => setState(() => _date = d!),
              ),
            ),
            _field(
              _time,
              'treatment.time',
              keyboard: TextInputType.datetime,
              check: (v) => normalizeTime(v!) == null ? t('check.time') : null,
            ),
            _amount(
              _size,
              enclosed ? 'use.size_room' : 'use.size_seed',
              _kind.sizeUnits,
              _sizeUnit,
              (u) {
                _sizeUnit = u;
                _calculate();
              },
            ),
            if (_sizeUnit != 'seeds')
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: _field(
                      _dose,
                      'treatment.dose',
                      keyboard: decimalKeyboard,
                      formatters: decimalInput,
                      onChanged: (_) => _calculate(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('dose ${_kind.name} ${_rate.label}'),
                      initialValue: _rate.label,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: t('treatment.unit'),
                      ),
                      items: [
                        for (final r in {
                          for (final r in [...standardRates(_kind), _rate])
                            r.label: r,
                        }.values)
                          DropdownMenuItem(
                            value: r.label,
                            child: Text(r.label),
                          ),
                      ],
                      onChanged: (v) {
                        setState(
                          () => _rate = [
                            ...standardRates(_kind),
                            _rate,
                          ].firstWhere((r) => r.label == v),
                        );
                        _calculate();
                      },
                    ),
                  ),
                ],
              ),
            _amount(
              _quantity,
              'use.quantity',
              quantityUnits,
              _quantityUnit,
              (u) => _quantityUnit = u,
            ),
            if (q != null && s != null)
              _padded(
                Text(
                  t('use.rate', {
                    'rate': formatRate(q / s),
                    'unit': '$_quantityUnit/${sizeUnitName(_sizeUnit)}',
                  }),
                ),
              ),
            if (_water case final w?
                when s != null && _rate.base == 'kg' && _sizeUnit != 'seeds')
              _padded(
                Text(
                  t('use.water', {
                    'from': formatRate(_litres(w.from, s)),
                    'to': formatRate(_litres(w.to, s)),
                  }),
                ),
              ),
            ..._batches(),
            _field(
              _place,
              enclosed ? 'use.place_room' : 'use.place_seed',
              check: enclosed ? _required : null,
            ),
            _padded(
              SuggestField(
                controller: _crop,
                label: t('use.crop'),
                options: [for (final key in cropCatalog.keys) t(key)],
                onChanged: _cropChosen,
                validator: enclosed ? null : _required,
              ),
            ),
            _field(_eppo, 'use.eppo'),
            if (enclosed) ...[
              _field(
                _bbch,
                'treatment.bbch',
                keyboard: TextInputType.datetime,
                check: (v) => isBbch(v!) ? null : t('check.bbch'),
              ),
              _padded(
                SuggestField(
                  controller: _method,
                  label: t('use.method'),
                  options: suggestions([
                    ..._known.map((x) => x.method),
                    t('use.method_spraying'),
                    t('use.method_fogging'),
                  ]),
                  validator: _required,
                ),
              ),
            ],
            SuggestField(
              controller: _reason,
              label: t('treatment.reason'),
              options: suggestions(_known.map((x) => x.reason)),
            ),
            if (widget.farm.can('other_use'))
              FilledButton(onPressed: _save, child: Text(t('action.save'))),
            if (old != null) ...[
              gap,
              if (widget.farm.mayRemove('other_use'))
                OutlinedButton(
                  onPressed: _delete,
                  child: Text(t('action.delete')),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
