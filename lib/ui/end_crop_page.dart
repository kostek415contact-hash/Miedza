import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/autofill.dart';
import '../domain/field_work.dart';
import '../domain/hints.dart';
import '../domain/models.dart';
import '../domain/treatment.dart';
import '../l10n/strings.dart';
import 'hint_boxes.dart';
import 'widgets.dart';

class EndCropPage extends StatefulWidget {
  const EndCropPage({super.key, required this.farm, required this.crop});

  final Farm farm;
  final Crop crop;

  @override
  State<EndCropPage> createState() => _EndCropPageState();
}

class _EndCropPageState extends State<EndCropPage> {
  final _yield = TextEditingController();
  final _total = TextEditingController();
  final _residue = TextEditingController();

  /// Off for a cut or a part of the harvest, after which the crop stays.
  bool _end = true;

  /// The total and the yield per hectare follow each other.
  void _convert(
    String typed,
    TextEditingController other,
    double Function(double) by,
  ) {
    final value = positive(typed);
    other.text = value == null || widget.crop.area == 0
        ? ''
        : formatAmount(by(value));
  }

  EndKind _how = EndKind.harvest;
  late DateTime _date = widget.farm.today;

  @override
  void dispose() {
    _yield.dispose();
    _total.dispose();
    _residue.dispose();
    super.dispose();
  }

  bool get _tooEarly =>
      widget.crop.sownOn != null && _date.isBefore(widget.crop.sownOn!);

  late final DateTime? _harvestFrom = harvestAllowedFrom(
    widget.farm.treatmentsOf(widget.crop.id),
  );

  Future<void> _finish() async {
    final from = _harvestFrom;
    if (_how == EndKind.harvest && from != null && _date.isBefore(from)) {
      final yes = await confirm(
        context,
        t('end.interval_title'),
        t('end.interval_question', {'date': formatDate(from)}),
        t('action.save'),
      );
      if (!yes || !mounted) return;
    }
    if (_how == EndKind.harvest && !_end) {
      widget.farm.saveWork(
        Work(
          id: Store.newId(),
          cropId: widget.crop.id,
          kind: WorkKind.harvest,
          date: _date,
          done: true,
          note: [
            if (_total.text.trim().isNotEmpty) '${_total.text.trim()} t',
            _residue.text.trim(),
          ].where((s) => s.isNotEmpty).join(', '),
        ),
      );
    } else {
      widget.farm.saveCrop(
        widget.crop.finish(
          _date,
          _how,
          yieldPerHa: _how == EndKind.harvest ? _yield.text.trim() : '',
          residue: _residue.text.trim(),
        ),
      );
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('end.title'))),
    body: PageBody(
      children: [
        Text(
          '${widget.crop.name} · ${formatHectares(widget.crop.area)} ha',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (_harvestFrom != null)
          Text(t('treatment.harvest_from', {'date': formatDate(_harvestFrom)})),
        gap,
        DropdownButtonFormField<EndKind>(
          initialValue: _how,
          decoration: InputDecoration(labelText: t('end.how')),
          items: [
            for (final k in EndKind.values)
              DropdownMenuItem(value: k, child: Text(t('end.${k.name}'))),
          ],
          onChanged: (v) => setState(() => _how = v!),
        ),
        gap,
        DateField(
          label: t('end.date'),
          value: _date,
          clearable: false,
          error: _tooEarly ? t('end.before_sowing') : null,
          onChanged: (d) => setState(() => _date = d!),
        ),
        gap,
        if (_how == EndKind.harvest) ...[
          TextField(
            controller: _total,
            keyboardType: decimalKeyboard,
            inputFormatters: decimalInput,
            decoration: InputDecoration(labelText: t('end.total')),
            onChanged: (v) =>
                _convert(v, _yield, (t) => t * 100 / widget.crop.area),
          ),
          gap,
          TextField(
            controller: _yield,
            keyboardType: decimalKeyboard,
            inputFormatters: decimalInput,
            decoration: InputDecoration(labelText: t('end.yield')),
            onChanged: (v) =>
                _convert(v, _total, (y) => y * widget.crop.area / 100),
          ),
          SwitchListTile(
            title: Text(t('end.close')),
            subtitle: Text(t('end.close.note')),
            value: _end,
            onChanged: (v) => setState(() => _end = v),
          ),
          gap,
        ],
        SuggestField(
          controller: _residue,
          label: t('end.residue'),
          options: suggestions(widget.farm.crops.map((c) => c.residue)),
        ),
        gap,
        HintBoxes(
          farm: widget.farm,
          operation: workOperation(WorkKind.harvest),
          crops: [widget.crop],
          date: _date,
        ),
        if (widget.farm.can('crop') && widget.farm.can('work'))
          FilledButton(
            onPressed: _tooEarly ? null : _finish,
            child: Text(
              t(_how == EndKind.harvest && !_end ? 'end.save' : 'crop.finish'),
            ),
          ),
      ],
    ),
  );
}
