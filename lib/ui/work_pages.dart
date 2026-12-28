import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/field_work.dart';
import '../domain/models.dart';
import '../domain/sowing.dart';
import '../domain/treatment.dart';
import '../l10n/strings.dart';
import 'fertilisation_form.dart';
import 'treatment_form.dart';
import 'widgets.dart';

typedef FieldStep = ({
  DateTime date,
  String title,
  List<String> notes,
  bool done,
  Widget? page,
  Ares area,
});

/// Everything done and planned on [crop], in the order of dates.
List<FieldStep> cropSteps(Farm farm, Crop crop) {
  final works = farm.worksOf(crop.id);
  final harvestFrom = harvestAllowedFrom(farm.treatmentsOf(crop.id));
  final steps = <FieldStep>[
    if (crop.sownOn != null && !works.any((w) => w.kind == WorkKind.sowing))
      (
        date: crop.sownOn!,
        title: t('work.kind.sowing'),
        notes: const [],
        done: true,
        page: null,
        area: crop.area,
      ),
    for (final w in works)
      (
        date: w.date,
        title: w.kind == WorkKind.other && w.note.isNotEmpty
            ? w.note
            : t('work.kind.${w.kind.name}'),
        notes: [
          if (w.kind != WorkKind.other && w.note.isNotEmpty) w.note,
          if (w.kind == WorkKind.sowing)
            if (positive(w.rate) case final rate?)
              t('sow.summary', {
                'rate': w.rate,
                'total': formatAmount(rate * crop.area / 100),
              }),
          if (!w.done && w.date.isBefore(farm.today)) t('work.overdue'),
          if (!w.done &&
              w.kind == WorkKind.harvest &&
              harvestFrom != null &&
              w.date.isBefore(harvestFrom))
            t('treatment.harvest_from', {'date': formatDate(harvestFrom)}),
        ],
        done: w.done,
        page: WorkForm(farm: farm, cropId: crop.id, work: w),
        area: crop.area,
      ),
    for (final x in farm.treatmentsOf(crop.id))
      (
        date: x.date,
        title: t('work.spray'),
        notes: [
          x.products.map((p) => p.name).join(', '),
          if (x.reason.isNotEmpty) x.reason,
        ],
        done: true,
        page: TreatmentForm(farm: farm, treatment: x),
        area: x.area,
      ),
    for (final f in farm.fertilisations.where((f) => f.cropId == crop.id))
      (
        date: f.date,
        title: t('work.fertilisation'),
        notes: ['${f.name} · ${f.dose} ${f.type.unit}'],
        done: true,
        page: FertilisationForm(farm: farm, entry: f),
        area: f.area,
      ),
    if (crop.ended)
      (
        date: crop.endedOn!,
        title: t('end.${crop.endKind!.name}'),
        notes: [t('work.ended')],
        done: true,
        page: null,
        area: crop.area,
      ),
  ];
  // entries of one day keep the order in which they are listed above
  final order = [for (var i = 0; i < steps.length; i++) i]
    ..sort((a, b) {
      final byDate = steps[a].date.compareTo(steps[b].date);
      return byDate != 0 ? byDate : a.compareTo(b);
    });
  return [for (final i in order) steps[i]];
}

/// Everything done and planned on one crop.
class WorkPage extends StatelessWidget {
  const WorkPage({super.key, required this.farm, required this.cropId});

  final Farm farm;
  final String cropId;

  void _open(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final crop = farm.crops.where((c) => c.id == cropId).firstOrNull;
      if (crop == null) return const Scaffold();
      final steps = cropSteps(farm, crop);
      return Scaffold(
        appBar: AppBar(title: Text('${t('work.title')} · ${crop.name}')),
        body: PageBody(
          children: [
            if (steps.isEmpty)
              Text(t('work.empty'), textAlign: TextAlign.center),
            for (var i = 0; i < steps.length; i++)
              Card(
                child: ListTile(
                  leading: Text('${i + 1}'),
                  title: Text(steps[i].title),
                  subtitle: Text(
                    [
                      steps[i].done
                          ? formatDate(steps[i].date)
                          : t('work.planned', {
                              'date': formatDate(steps[i].date),
                            }),
                      ...steps[i].notes,
                    ].join('\n'),
                  ),
                  trailing: Icon(steps[i].done ? Icons.check : Icons.schedule),
                  onTap: steps[i].page == null
                      ? null
                      : () => _open(context, steps[i].page!),
                ),
              ),
            gap,
            FilledButton(
              onPressed: () =>
                  _open(context, WorkForm(farm: farm, cropId: cropId)),
              child: Text(t('work.add')),
            ),
            gap,
            OutlinedButton(
              onPressed: () =>
                  _open(context, TreatmentForm(farm: farm, cropId: cropId)),
              child: Text(t('treatment.add')),
            ),
            gap,
            OutlinedButton(
              onPressed: () =>
                  _open(context, FertilisationForm(farm: farm, cropId: cropId)),
              child: Text(t('fert.add')),
            ),
          ],
        ),
      );
    },
  );
}

class WorkForm extends StatefulWidget {
  const WorkForm({
    super.key,
    required this.farm,
    required this.cropId,
    this.work,
    this.kind,
  });

  final Farm farm;
  final String cropId;
  final Work? work;

  /// What a new entry starts as.
  final WorkKind? kind;

  @override
  State<WorkForm> createState() => _WorkFormState();
}

class _WorkFormState extends State<WorkForm> {
  late final w = widget.work;
  late WorkKind _kind = w?.kind ?? widget.kind ?? WorkKind.ploughing;
  late DateTime _date = w?.date ?? widget.farm.today;
  late bool _done = w?.done ?? true;
  late final _note = TextEditingController(text: w?.note);
  late final _plants = TextEditingController(text: w?.plants);
  late final _tgw = TextEditingController(text: w?.tgw);
  late final _germination = TextEditingController(text: w?.germination);
  late final _rate = TextEditingController(text: w?.rate);

  /// The rate follows the three numbers once all are there.
  void _calculate() {
    final plants = positive(_plants.text), tgw = positive(_tgw.text);
    final germination = positive(_germination.text);
    if (plants != null &&
        tgw != null &&
        germination != null &&
        germination <= 100) {
      _rate.text = formatAmount(seedRate(plants, tgw, germination));
    }
    setState(() {});
  }

  List<Widget> _sowing() {
    final crop = widget.farm.crops
        .where((c) => c.id == widget.cropId)
        .firstOrNull;
    final rate = positive(_rate.text);
    Widget field(
      TextEditingController c,
      String label,
      ValueChanged<String> onChanged,
    ) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: decimalKeyboard,
        inputFormatters: decimalInput,
        decoration: InputDecoration(labelText: t(label)),
        onChanged: onChanged,
      ),
    );
    return [
      field(_plants, 'sow.plants', (_) => _calculate()),
      field(_tgw, 'sow.tgw', (_) => _calculate()),
      field(_germination, 'sow.germination', (_) => _calculate()),
      field(_rate, 'sow.rate', (_) => setState(() {})),
      if (crop != null && rate != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            t('sow.total', {
              'kg': formatAmount(rate * crop.area / 100),
              'area': formatHectares(crop.area),
            }),
          ),
        ),
    ];
  }

  @override
  void dispose() {
    for (final c in [_plants, _tgw, _germination, _rate]) {
      c.dispose();
    }
    _note.dispose();
    super.dispose();
  }

  void _save() {
    widget.farm.saveWork(
      Work(
        id: w?.id ?? Store.newId(),
        cropId: widget.cropId,
        kind: _kind,
        date: _date,
        done: _done,
        note: _note.text.trim(),
        plants: _kind == WorkKind.sowing ? _plants.text.trim() : '',
        tgw: _kind == WorkKind.sowing ? _tgw.text.trim() : '',
        germination: _kind == WorkKind.sowing ? _germination.text.trim() : '',
        rate: _kind == WorkKind.sowing ? _rate.text.trim() : '',
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final yes = await confirm(
      context,
      t('action.delete'),
      t('work.confirm_delete'),
      t('action.delete'),
    );
    if (!yes || !mounted) return;
    widget.farm.deleteWork(w!.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t(w == null ? 'work.add' : 'work.edit'))),
    body: PageBody(
      children: [
        DropdownButtonFormField<WorkKind>(
          initialValue: _kind,
          isExpanded: true,
          decoration: InputDecoration(labelText: t('work.kind')),
          items: [
            for (final k in WorkKind.values)
              DropdownMenuItem(value: k, child: Text(t('work.kind.${k.name}'))),
          ],
          onChanged: (v) => setState(() => _kind = v!),
        ),
        gap,
        DateField(
          label: t('work.date'),
          value: _date,
          clearable: false,
          // a day ahead can only be a plan
          onChanged: (d) => setState(() {
            _date = d!;
            _done = !d.isAfter(widget.farm.today);
          }),
        ),
        SwitchListTile(
          title: Text(t('work.done')),
          value: _done,
          onChanged: (v) => setState(() => _done = v),
        ),
        if (_kind == WorkKind.sowing) ..._sowing(),
        TextField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: t('work.note')),
        ),
        gap,
        FilledButton(onPressed: _save, child: Text(t('action.save'))),
        if (w != null) ...[
          gap,
          OutlinedButton(onPressed: _delete, child: Text(t('action.delete'))),
        ],
      ],
    ),
  );
}
