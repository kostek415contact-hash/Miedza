import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/register_asset.dart';
import '../data/store.dart';
import '../domain/autofill.dart';
import '../domain/checks.dart';
import '../domain/crop_catalog.dart';
import '../domain/field_work.dart';
import '../domain/other_use.dart';
import '../l10n/strings.dart';
import 'widgets.dart';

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

  @override
  void dispose() {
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
      decoration: InputDecoration(labelText: t(label), errorMaxLines: 2),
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
          onChanged: (_) => setState(() {}),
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
      appBar: AppBar(title: Text(t('use.title'))),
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
                }),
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
              _quantity,
              'use.quantity',
              quantityUnits,
              _quantityUnit,
              (u) => _quantityUnit = u,
            ),
            _amount(
              _size,
              enclosed ? 'use.size_room' : 'use.size_seed',
              _kind.sizeUnits,
              _sizeUnit,
              (u) => _sizeUnit = u,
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
            _field(_reason, 'treatment.reason'),
            FilledButton(onPressed: _save, child: Text(t('action.save'))),
            if (old != null) ...[
              gap,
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
