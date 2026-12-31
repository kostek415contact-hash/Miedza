import 'package:material_ui/material_ui.dart';

import '../../data/maps/crop_shapes.dart';
import '../../data/core/farm.dart';
import '../../data/core/store.dart';
import '../../domain/records/autofill.dart';
import '../../domain/records/field_work.dart';
import '../../domain/records/hints.dart';
import '../../domain/fields/models.dart';
import '../../domain/fields/sowing.dart';
import '../../domain/records/treatment.dart';
import '../../l10n/strings.dart';
import '../fields/crop_form.dart';
import '../fields/end_crop_page.dart';
import 'fertilisation_form.dart';
import '../fields/field_map.dart';
import '../common/hint_boxes.dart';
import '../fields/shape_page.dart';
import '../common/stage.dart';
import 'treatment_form.dart';
import '../common/widgets.dart';
import '../common/mock.dart';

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
  final ids = farm.idsOf(crop.id);
  final works = [for (final id in ids) ...farm.worksOf(id)];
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
          if (w.machine.isNotEmpty) w.machine,
          if (w.depth.isNotEmpty) '${w.depth} cm',
          if (w.worker.isNotEmpty) w.worker,
          if (w.hours.isNotEmpty) '${w.hours} h',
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
    for (final f in farm.fertilisations.where((f) => ids.contains(f.cropId)))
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

/// The card of one crop: where it is, what was done and what is planned.
class WorkPage extends StatelessWidget {
  const WorkPage({super.key, required this.farm, required this.cropId});

  final Farm farm;
  final String cropId;

  void _open(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  /// The form of the crop; a deleted crop takes its card with it.
  Future<void> _edit(BuildContext context, Crop crop) async {
    final navigator = Navigator.of(context);
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => CropForm(farm: farm, crop: crop),
      ),
    );
    if (context.mounted && !farm.crops.any((c) => c.id == cropId)) {
      navigator.pop();
    }
  }

  /// What kind of work is to be written down.
  Future<void> _record(BuildContext context) async {
    final page = await showModalBottomSheet<Widget>(
      context: context,
      builder: (sheet) {
        Widget choice(String key, IconData icon, Widget page) => ListTile(
          leading: Icon(icon),
          title: Text(t(key)),
          onTap: () => Navigator.pop(sheet, page),
        );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (farm.can('work'))
                choice(
                  'work.add',
                  Icons.agriculture,
                  WorkForm(farm: farm, cropId: cropId),
                ),
              if (farm.can('treatment'))
                choice(
                  'treatment.add',
                  Icons.water_drop_outlined,
                  TreatmentForm(farm: farm, cropId: cropId),
                ),
              if (farm.can('fertilisation'))
                choice(
                  'fert.add',
                  Icons.grain,
                  FertilisationForm(farm: farm, cropId: cropId),
                ),
            ],
          ),
        );
      },
    );
    if (page != null && context.mounted) _open(context, page);
  }

  IconData _icon(Widget? page) => switch (page) {
    TreatmentForm() => Icons.water_drop_outlined,
    FertilisationForm() => Icons.grain,
    _ => Icons.agriculture,
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final crop = farm.crops.where((c) => c.id == cropId).firstOrNull;
      // deleted here or on another device: never a page with no way out
      if (crop == null) {
        return Scaffold(
          appBar: AppBar(automaticallyImplyLeading: false),
          body: Center(child: Text(t('crop.gone'))),
          bottomNavigationBar: const FormFooter(),
        );
      }
      final theme = Theme.of(context);
      final steps = cropSteps(farm, crop);
      final here = [
        for (final part in crop.parts)
          for (final p in farm.allParcels)
            if (p.id == part.parcelId) p,
      ];
      final soil = [
        for (final s in farm.soilTests)
          if (here.any((p) => p.id == s.parcelId)) s,
      ]..sort((a, b) => b.date.compareTo(a.date));
      final chips = [
        '${formatHectares(crop.area)} ha',
        if (soil.isNotEmpty) t('soil.category.${soil.first.category.name}'),
        if (soil.isNotEmpty && soil.first.ph.isNotEmpty) 'pH ${soil.first.ph}',
      ];
      final canRecord =
          farm.can('work') ||
          farm.can('treatment') ||
          farm.can('fertilisation');
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${crop.plotLabel} ${crop.name}'.trim()),
              Text(
                t('fields.parcel', {
                  'numbers': here.map((p) => p.number).join(', '),
                }),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            if (farm.can('crop'))
              IconButton(
                tooltip: t('crop.edit'),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _edit(context, crop),
              ),
          ],
        ),
        body: PageBody(
          children: [
            if (farm.geometryOf(crop) != null)
              FieldMap(
                farm: farm,
                crop: crop,
                height: 150,
                onTap: () =>
                    _open(context, CropShapePage(farm: farm, cropId: crop.id)),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [for (final c in chips) Chip(label: Text(c))],
            ),
            gap,
            if (steps.isEmpty)
              Text(t('work.empty'), textAlign: TextAlign.center),
            for (final step in steps)
              Card(
                child: ListTile(
                  leading: Icon(_icon(step.page)),
                  title: Text(
                    step.title,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    [
                      step.done
                          ? formatDate(step.date)
                          : t('work.planned', {'date': formatDate(step.date)}),
                      ...step.notes,
                    ].join('\n'),
                  ),
                  trailing: Icon(step.done ? Icons.check : Icons.schedule),
                  onTap: step.page == null
                      ? null
                      : () => _open(context, step.page!),
                ),
              ),
            if (!crop.ended && farm.can('crop')) ...[
              gap,
              OutlinedButton(
                onPressed: () =>
                    _open(context, EndCropPage(farm: farm, crop: crop)),
                child: Text(t('crop.finish')),
              ),
            ],
          ],
        ),
        bottomNavigationBar: FormFooter(
          label: canRecord ? t('work.record') : null,
          onPressed: () => _record(context),
        ),
      );
    },
  );
}

class WorkForm extends StatefulWidget {
  const WorkForm({
    super.key,
    required this.farm,
    this.cropId,
    this.work,
    this.kind,
    this.date,
  });

  final Farm farm;

  /// Preselected crop; a new entry may take several.
  final String? cropId;
  final Work? work;

  /// What a new entry starts as.
  final WorkKind? kind;

  /// What a spoken sentence already said about a new entry.
  final DateTime? date;

  @override
  State<WorkForm> createState() => _WorkFormState();
}

class _WorkFormState extends State<WorkForm> {
  late final w = widget.work;
  late WorkKind _kind = w?.kind ?? widget.kind ?? WorkKind.ploughing;
  late DateTime _date = w?.date ?? widget.date ?? widget.farm.today;
  late bool _done = w?.done ?? !_date.isAfter(widget.farm.today);
  late final _note = TextEditingController(text: w?.note);
  late final _depth = TextEditingController(text: w?.depth);
  late final _machine = TextEditingController(text: w?.machine);
  late final _worker = TextEditingController(text: w?.worker);
  late final _hours = TextEditingController(text: w?.hours);

  /// The growing crops of the season, to pick from in a new entry.
  late final List<Crop> _choice = [
    for (final c in widget.farm.crops)
      if (c.id == widget.cropId ||
          (w == null && c.season == widget.farm.season && !c.ended))
        c,
  ];
  late final Set<String> _picked = {
    ?widget.cropId,
    if (widget.cropId == null && _choice.length == 1) _choice.single.id,
  };
  late final List<Work> _earlier = [
    for (final c in widget.farm.crops) ...widget.farm.worksOf(c.id),
  ]..sort((a, b) => b.date.compareTo(a.date));

  /// Whether machine and depth were taken from an earlier entry.
  bool _filled = false;

  List<Crop> get _crops => [
    for (final c in _choice)
      if (_picked.contains(c.id)) c,
  ];
  int get _area => _crops.fold(0, (sum, c) => sum + c.area);

  @override
  void initState() {
    super.initState();
    if (w == null) {
      _fillFromLast();
      _fillSowing();
    }
  }

  /// Sowing of a plant done before: the same density and seed, unless typed.
  void _fillSowing() {
    if (w != null || _kind != WorkKind.sowing) return;
    final names = {for (final c in _crops) c.name};
    final ids = {
      for (final c in widget.farm.crops)
        if (names.contains(c.name)) c.id,
    };
    final last = _earlier
        .where((x) => x.kind == WorkKind.sowing && ids.contains(x.cropId))
        .firstOrNull;
    if (last == null) return;
    for (final (field, value) in [
      (_plants, last.plants),
      (_tgw, last.tgw),
      (_germination, last.germination),
      (_rate, last.rate),
      (_depth, last.depth),
    ]) {
      if (field.text.trim().isEmpty && value.isNotEmpty) {
        field.text = value;
        _filled = true;
      }
    }
  }

  /// What the last work of this kind was done with.
  void _fillFromLast() {
    final last = _earlier.where((x) => x.kind == _kind).firstOrNull;
    _machine.text = last?.machine ?? '';
    _depth.text = last?.depth ?? '';
    _worker.text = last?.worker ?? _earlier.firstOrNull?.worker ?? '';
    _filled = _machine.text.isNotEmpty || _depth.text.isNotEmpty;
  }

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
    final area = _area;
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
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: NumberStep(
          controller: _rate,
          label: t('sow.rate'),
          onChanged: () => setState(() {}),
        ),
      ),
      if (area > 0 && rate != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            t('sow.total', {
              'kg': formatAmount(rate * area / 100),
              'area': formatHectares(area),
            }),
          ),
        ),
    ];
  }

  @override
  void dispose() {
    for (final c in [
      _plants,
      _tgw,
      _germination,
      _rate,
      _depth,
      _machine,
      _worker,
      _hours,
    ]) {
      c.dispose();
    }
    _note.dispose();
    super.dispose();
  }

  bool get _deep =>
      _kind == WorkKind.ploughing ||
      _kind == WorkKind.cultivation ||
      _kind == WorkKind.sowing;

  /// One record for every picked crop; the hours are shared by area.
  void _save() {
    final crops = _crops;
    if (crops.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('work.pick'))));
      return;
    }
    final hours = positive(_hours.text);
    final area = _area;
    final sowing = _kind == WorkKind.sowing;
    final before = {
      for (final crop in crops)
        for (final x in widget.farm.worksOf(crop.id)) x.id,
    };
    for (final crop in crops) {
      widget.farm.saveWork(
        Work(
          id: w?.id ?? Store.newId(),
          cropId: crop.id,
          kind: _kind,
          date: _date,
          done: _done,
          note: _note.text.trim(),
          depth: _deep ? _depth.text.trim() : '',
          machine: _machine.text.trim(),
          worker: _worker.text.trim(),
          hours: crops.length == 1 || hours == null || area == 0
              ? _hours.text.trim()
              : formatAmount(hours * crop.area / area),
          plants: sowing ? _plants.text.trim() : '',
          tgw: sowing ? _tgw.text.trim() : '',
          germination: sowing ? _germination.text.trim() : '',
          rate: sowing ? _rate.text.trim() : '',
        ),
      );
    }
    if (w != null) return Navigator.pop(context);
    final farm = widget.farm;
    final ids = [
      for (final crop in crops)
        farm
            .worksOf(crop.id)
            .where((x) => x.kind == _kind && !before.contains(x.id))
            .map((x) => x.id),
    ].expand((x) => x).toList();
    showSaved(
      context,
      title:
          '${t('work.kind.${_kind.name}')} · '
          '${crops.map((c) => c.name).toSet().join(', ')}',
      lines: [savedWhen(_date, area)],
      undo: farm.mayRemove('work') ? () => ids.forEach(farm.deleteWork) : null,
    );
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

  String _numbersOf(Crop c) {
    final numbers = {for (final p in widget.farm.allParcels) p.id: p.number};
    return t('parcel.title', {
      'number': c.parts.map((p) => numbers[p.parcelId] ?? '?').join(', '),
    });
  }

  var _allKinds = false;

  /// The daily works first; the picked one is always among them.
  List<WorkKind> get _kinds => _allKinds
      ? WorkKind.values
      : {
          WorkKind.ploughing,
          WorkKind.sowing,
          WorkKind.harvest,
          WorkKind.cultivation,
          _kind,
        }.toList();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(
        w != null
            ? t('work.edit')
            : t(_kind == WorkKind.sowing ? 'work.page.sowing' : 'work.page'),
      ),
    ),
    bottomNavigationBar: FormFooter(
      label: widget.farm.can('work') ? t('action.save') : null,
      onPressed: _save,
    ),
    body: PageBody(
      children: [
        WorkScene(switch (_kind) {
          WorkKind.sowing => Scene.sow,
          WorkKind.harvest || WorkKind.mowing => Scene.harvest,
          _ => Scene.drive,
        }),
        Head(t('work.what')),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final k in _kinds)
              ChoiceChip(
                label: Text(t('work.kind.${k.name}')),
                selected: _kind == k,
                onSelected: (_) => setState(() {
                  _kind = k;
                  if (w == null) _fillFromLast();
                  _fillSowing();
                }),
              ),
            if (!_allKinds)
              ActionChip(
                label: Text(t('work.other_kinds')),
                onPressed: () => setState(() => _allKinds = true),
              ),
          ],
        ),
        gap,
        if (w == null && _choice.length > 1) ...[
          Head(t('work.fields')),
          for (final c in _choice)
            InfoCard(
              title: c.name,
              sub: '${_numbersOf(c)} · ${formatHectares(c.area)} ha',
              trailing: _picked.contains(c.id) ? '✓' : null,
              warn: _picked.contains(c.id),
              onTap: () => setState(() {
                _picked.contains(c.id)
                    ? _picked.remove(c.id)
                    : _picked.add(c.id);
                _fillSowing();
              }),
            ),
          if (_area > 0) Text(t('work.area', {'area': formatHectares(_area)})),
          gap,
        ],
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
        MoreData(
          open: w != null,
          children: [
            if (_deep) ...[
              TextField(
                controller: _depth,
                keyboardType: decimalKeyboard,
                inputFormatters: decimalInput,
                decoration: InputDecoration(labelText: t('work.depth')),
              ),
              gap,
            ],
            SuggestField(
              controller: _machine,
              label: t('work.machine'),
              options: [
                ...suggestions(_earlier.map((x) => x.machine)),
                ...widget.farm.machines.map((m) => m.name),
              ],
            ),
            gap,
            SuggestField(
              controller: _worker,
              label: t('work.worker'),
              capitalization: TextCapitalization.words,
              options: suggestions(_earlier.map((x) => x.worker)),
            ),
            gap,
            TextField(
              controller: _hours,
              keyboardType: decimalKeyboard,
              inputFormatters: decimalInput,
              decoration: InputDecoration(labelText: t('work.hours')),
            ),
            gap,
            if (_filled) ...[Text(t('work.filled')), gap],
            SuggestField(
              controller: _note,
              label: t('work.note'),
              options: suggestions([
                for (final w in _earlier)
                  if (w.kind == _kind) w.note,
              ]),
            ),
            gap,
          ],
        ),
        HintBoxes(
          farm: widget.farm,
          operation: workOperation(_kind),
          crops: _crops,
          date: _date,
        ),
        if (w != null) ...[
          gap,
          if (widget.farm.mayRemove('work'))
            OutlinedButton(onPressed: _delete, child: Text(t('action.delete'))),
        ],
      ],
    ),
  );
}
