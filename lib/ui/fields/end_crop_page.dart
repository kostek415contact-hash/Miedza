import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/core/store.dart';
import '../../domain/records/autofill.dart';
import '../../domain/records/field_work.dart';
import '../../domain/records/hints.dart';
import '../../domain/fields/models.dart';
import '../../domain/records/treatment.dart';
import '../../l10n/strings.dart';
import '../common/hint_boxes.dart';
import '../common/stage.dart';
import '../common/widgets.dart';

class EndCropPage extends StatefulWidget {
  const EndCropPage({
    super.key,
    required this.farm,
    required this.crop,
    this.date,
    this.total,
  });

  final Farm farm;
  final Crop crop;

  /// What a spoken sentence already said: the day and the tonnes.
  final DateTime? date;
  final String? total;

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
  late DateTime _date = widget.date ?? widget.farm.today;

  @override
  void initState() {
    super.initState();
    // what was done with the residue of this plant the last time
    final before = [
      for (final c in widget.farm.crops)
        if (c.name == widget.crop.name && c.residue.isNotEmpty) c,
    ]..sort((a, b) => b.season.compareTo(a.season));
    _residue.text = before.firstOrNull?.residue ?? '';
    if (widget.total case final total?) {
      _total.text = total;
      _convert(total, _yield, (t) => t * 100 / widget.crop.area);
    }
  }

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
      final id = Store.newId();
      final farm = widget.farm;
      farm.saveWork(
        Work(
          id: id,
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
      return showSaved(
        context,
        title: '${t('work.kind.harvest')} · ${widget.crop.name}',
        lines: [savedWhen(_date, widget.crop.area)],
        undo: farm.mayRemove('work') ? () => farm.deleteWork(id) : null,
      );
    } else {
      final farm = widget.farm, before = widget.crop;
      widget.farm.saveCrop(
        widget.crop.finish(
          _date,
          _how,
          yieldPerHa: _how == EndKind.harvest ? _yield.text.trim() : '',
          residue: _residue.text.trim(),
        ),
      );
      showSaved(
        context,
        title: '${t('end.${_how.name}')} · ${before.name}',
        lines: [savedWhen(_date, before.area)],
        undo: farm.can('crop') ? () => farm.saveCrop(before) : null,
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t('end.title')),
    ),
    bottomNavigationBar: FormFooter(
      label: widget.farm.can('crop') && widget.farm.can('work')
          ? t(_how == EndKind.harvest && !_end ? 'end.save' : 'crop.finish')
          : null,
      onPressed: _tooEarly ? null : _finish,
    ),
    body: PageBody(
      children: [
        const WorkScene(Scene.harvest),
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
          NumberStep(
            controller: _total,
            label: t('end.total'),
            onChanged: () => _convert(
              _total.text,
              _yield,
              (t) => t * 100 / widget.crop.area,
            ),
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
      ],
    ),
  );
}
