import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/autofill.dart';
import '../domain/field_work.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import 'widgets.dart';

class FertilisationForm extends StatefulWidget {
  const FertilisationForm({
    super.key,
    required this.farm,
    this.entry,
    this.cropId,
  });

  final Farm farm;
  final Fertilisation? entry;
  final String? cropId;

  @override
  State<FertilisationForm> createState() => _FertilisationFormState();
}

class _FertilisationFormState extends State<FertilisationForm> {
  final _form = GlobalKey<FormState>();
  late final e = widget.entry;
  late final List<Fertilisation> _known = widget.farm.fertilisations;
  late final List<Crop> _crops = [
    for (final c in widget.farm.crops)
      if (c.season == widget.farm.season || c.id == e?.cropId) c,
  ];
  late Crop? _crop = _crops
      .where((c) => c.id == (e?.cropId ?? widget.cropId))
      .firstOrNull;
  late DateTime _date = e?.date ?? widget.farm.today;
  late DateTime? _ploughedOn = e?.ploughedOn;
  late FertiliserType _type = e?.type ?? FertiliserType.mineral;
  late final _name = TextEditingController(text: e?.name);
  late final _dose = TextEditingController(text: e?.dose);
  late final _content = TextEditingController(text: e?.content);
  late final _area = TextEditingController(
    text: formatHectares(e?.area ?? _crop?.area ?? 0),
  );

  @override
  void dispose() {
    for (final c in [_name, _dose, _content, _area]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Type, content and dose from the last use of this fertiliser.
  void _nameChosen(String name) {
    final last = _known.where((f) => f.name == name).firstOrNull;
    if (last == null) return;
    setState(() {
      _type = last.type;
      _content.text = last.content;
      _dose.text = last.dose;
    });
  }

  String get _numbers {
    final numbers = {for (final p in widget.farm.parcels) p.id: p.number};
    return _crop!.parts.map((p) => numbers[p.parcelId] ?? '?').join(', ');
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final crop = _crop!;
    final entry = Fertilisation(
      id: e?.id ?? Store.newId(),
      cropId: crop.id,
      date: _date,
      area: parseHectares(_area.text)!,
      cropArea: crop.area,
      cropName: crop.name,
      parcels: _numbers,
      plotLabel: crop.plotLabel,
      name: _name.text.trim(),
      type: _type,
      dose: _dose.text.trim(),
      content: _content.text.trim(),
      ploughedOn: _type.natural ? _ploughedOn : null,
    );
    final period = nitrogenPeriodWarning(_date);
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
    widget.farm.saveFertilisation(entry);
    Navigator.pop(context);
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

  Widget _number(TextEditingController controller, String label) =>
      TextFormField(
        controller: controller,
        keyboardType: decimalKeyboard,
        inputFormatters: decimalInput,
        decoration: InputDecoration(labelText: label),
        onChanged: (_) => setState(() {}),
        validator: (v) => positive(v!) == null ? t('fert.positive') : null,
      );

  @override
  Widget build(BuildContext context) {
    final dose = positive(_dose.text);
    final content = positive(_content.text);
    final area = parseHectares(_area.text);
    final perHa = dose == null || content == null
        ? null
        : _type.nitrogen(dose, content);
    return Scaffold(
      appBar: AppBar(title: Text(t(e == null ? 'fert.add' : 'fert.edit'))),
      body: Form(
        key: _form,
        child: PageBody(
          children: [
            if (_crops.isEmpty)
              Text(t('treatment.no_crops'))
            else ...[
              DropdownButtonFormField<String>(
                initialValue: _crop?.id,
                isExpanded: true,
                decoration: InputDecoration(labelText: t('treatment.crop')),
                items: [
                  for (final c in _crops)
                    DropdownMenuItem(
                      value: c.id,
                      child: Text(
                        [
                          c.plotLabel,
                          c.name,
                          '${formatHectares(c.area)} ha',
                        ].where((s) => s.isNotEmpty).join(' · '),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (id) => setState(() {
                  _crop = _crops.firstWhere((c) => c.id == id);
                  _area.text = formatHectares(_crop!.area);
                }),
                validator: (v) => v == null ? t('error.required') : null,
              ),
              gap,
              DateField(
                label: t('fert.date'),
                value: _date,
                clearable: false,
                onChanged: (d) => setState(() => _date = d!),
              ),
              gap,
              SuggestField(
                controller: _name,
                label: t('fert.name'),
                options: suggestions(_known.map((f) => f.name)),
                onChanged: _nameChosen,
                validator: (v) =>
                    v!.trim().isEmpty ? t('error.required') : null,
              ),
              gap,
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
                onChanged: (v) => setState(() => _type = v!),
              ),
              gap,
              _number(_dose, t('fert.dose', {'unit': _type.unit})),
              gap,
              _number(_content, t('fert.content.${_type.name}')),
              gap,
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
              if (_type.natural) ...[
                gap,
                DateField(
                  label: t('fert.ploughed_on'),
                  value: _ploughedOn,
                  onChanged: (d) => setState(() => _ploughedOn = d),
                ),
              ],
              gap,
              if (perHa != null)
                Text(
                  t('fert.result', {
                    'perHa': formatAmount(perHa),
                    'total': area == null
                        ? '?'
                        : formatAmount(perHa * area / 100),
                  }),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              gap,
              FilledButton(onPressed: _save, child: Text(t('action.save'))),
              if (e != null) ...[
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
