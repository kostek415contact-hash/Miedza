import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../data/farm.dart';
import '../data/husbandry.dart';
import '../data/store.dart';
import '../data/updater.dart';
import '../data/vet_register.dart';
import '../domain/animals.dart';
import '../domain/autofill.dart';
import '../domain/business.dart';
import '../domain/field_work.dart';
import '../domain/herd.dart';
import '../domain/vet.dart';
import '../l10n/strings.dart';
import 'farm_icons.dart';
import 'herd_moves_page.dart';
import 'herd_plan.dart';
import 'stage.dart';
import 'widgets.dart';
import 'kit.dart';

void _open(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

String ageLabel(DateTime born, DateTime today) {
  var months = (today.year - born.year) * 12 + today.month - born.month;
  if (today.day < born.day) months--;
  if (months < 0) months = 0;
  return t('herd.age', {'years': months ~/ 12, 'months': months % 12});
}

Future<DateTime?> _pickDay(BuildContext context, DateTime today) =>
    showDatePicker(
      context: context,
      initialDate: today,
      firstDate: DateTime(today.year - 2),
      lastDate: today,
    );

/// Everything about one animal. Pops "show" or "move" for the plan.
class AnimalCardPage extends StatelessWidget {
  const AnimalCardPage({super.key, required this.farm, required this.id});

  final Farm farm;
  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final a = farm.animals.where((x) => x.id == id).firstOrNull;
      if (a == null || a.goneEvent.isNotEmpty) {
        return Scaffold(
          bottomNavigationBar: const FormFooter(),
          appBar: AppBar(automaticallyImplyLeading: false),
          body: const SizedBox(),
        );
      }
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(animalLabel(a)),
          actions: [
            const TourButton('animal'),
            IconButton(
              tooltip: t('herd.animal.edit'),
              icon: const Icon(Icons.edit),
              onPressed: () => _open(
                context,
                AnimalDataForm(farm: farm, species: a.kind.species, animal: a),
              ),
            ),
          ],
        ),
        bottomNavigationBar: FormFooter(
          label: farm.can('vet_treatment') ? t('herd.health.add') : null,
          onPressed: () => _open(context, TreatingForm(farm: farm, animal: a)),
        ),
        body: PageBody(children: _content(context, a)),
      );
    },
  );

  List<Widget> _content(BuildContext context, Animal a) {
    final pig = a.kind.species == Species.pigs;
    final building = farm.buildings
        .where((b) => b.id == a.building)
        .firstOrNull;
    final log = farm.treatings.where((x) => x.animal == a.id).toList();
    final colors = Theme.of(context).colorScheme;
    Widget row(String key, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(t(key)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    Widget box(List<Widget> children, {Color? color}) => Card(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
    Widget head(String key) =>
        Text(t(key), style: Theme.of(context).textTheme.titleMedium);
    final plan = breedingPlan(a, farm.today, farm.herdDays(a.kind.species));
    final next = plan.firstOrNull;
    return [
      TourMark(
        'animal.head',
        child: Card(
          child: ListTile(
            leading: FarmIcon(kindIcon(a.kind), size: 44),
            title: Text(
              '${a.tag}${a.kind.group ? '' : ' · ${t('herd.tag.${a.tagState.name}')}'}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              [
                t('herd.kind.${a.kind.name}'),
                if (a.born case final born?) ageLabel(born, farm.today),
                placeLabel(a.place),
              ].join(' · '),
            ),
          ),
        ),
      ),
      if (next != null)
        box([
          Text(
            '${t('herd.next.${next.what}')}: ${formatDate(next.date)}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
        ], color: colors.tertiaryContainer),
      box([
        row('herd.field.kind', t('herd.kind.${a.kind.name}')),
        if (a.kind.group) row('animal.count', '${a.count}'),
        if (a.female case final female?)
          row('herd.field.sex', t(female ? 'animal.female' : 'animal.male')),
        if (a.born case final born?) ...[
          row('herd.field.born', formatDate(born)),
          row('herd.field.age', ageLabel(born, farm.today)),
        ],
        row(pig ? 'herd.field.own_number' : 'animal.tag', a.tag),
        if (farm.ownerName(a.owner) case final owner when owner.isNotEmpty)
          row('owner.field', owner),
      ]),
      TourMark(
        'animal.place',
        child: box([
          row('herd.field.building', building?.name ?? t('herd.place.none')),
          if (building != null && a.place.isNotEmpty) ...[
            row('herd.field.keeping', t('herd.keeping.${a.place[0]}')),
            row('herd.field.place', placeLabel(a.place)),
          ],
          if (farm.buildings.where((b) => b.id == a.toBuilding).firstOrNull
              case final to?)
            row('moves.planned', '${to.name}, ${placeLabel(a.toPlace)}'),
          gap,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (a.place.isNotEmpty)
                OutlinedButton(
                  onPressed: () => Navigator.pop(context, 'show'),
                  child: Text(t('herd.show')),
                ),
              if (farm.can('animal') &&
                  farm.buildings.any((b) => b.species == a.kind.species))
                OutlinedButton(
                  onPressed: () => Navigator.pop(context, 'move'),
                  child: Text(t('herd.move')),
                ),
              if (farm.can('animal') &&
                  farm.buildings.any((b) => b.species == a.kind.species))
                OutlinedButton(
                  onPressed: () =>
                      _open(context, MovesPage(farm: farm, animal: a.id)),
                  child: Text(t('moves.plan')),
                ),
            ],
          ),
        ]),
      ),
      if (a.kind.breeds && a.female != false)
        box([
          head('herd.breeding'),
          if (a.heat case final d?) row('herd.field.heat', formatDate(d)),
          if (a.bred case final d?) row('herd.field.bred', formatDate(d)),
          if (a.calved case final d?)
            row('herd.field.gave_birth.${a.kind.species.name}', formatDate(d)),
          for (final e in plan) row('herd.next.${e.what}', formatDate(e.date)),
          Text(t('herd.estimate')),
          gap,
          if (farm.can('animal'))
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, field) in [
                  ('herd.field.heat', 'heat'),
                  ('herd.field.bred', 'bred'),
                  ('herd.gave_birth.${a.kind.species.name}', 'calved'),
                ])
                  OutlinedButton(
                    onPressed: () async {
                      final day = await _pickDay(context, farm.today);
                      if (day == null) return;
                      final iso = day.toIso8601String().substring(0, 10);
                      farm.saveAnimal(
                        a.change({
                          'heat': null,
                          'bred': null,
                          'calved': null,
                          field: iso,
                          if (field == 'calved')
                            'kind': HerdKind.mother(a.kind.species).name,
                        }),
                      );
                    },
                    child: Text(t(label)),
                  ),
              ],
            ),
        ]),
      if (!a.kind.group)
        box([
          head('herd.tag_state'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in TagState.values)
                ChoiceChip(
                  label: Text(t('herd.tag.${s.name}')),
                  selected: a.tagState == s,
                  onSelected: !farm.can('animal')
                      ? null
                      : (_) => farm.saveAnimal(a.change({'tag_state': s.name})),
                ),
            ],
          ),
        ]),
      box([
        head('herd.health'),
        if (log.isEmpty) Text(t('herd.health.none')),
        for (final x in log)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${formatDate(x.date)} · ${x.what}'),
            subtitle: Text(
              [
                [
                  x.drug,
                  if (x.days > 1) t('herd.days', {'days': x.days}),
                  x.vet,
                ].where((s) => s.isNotEmpty).join(' · '),
                if (x.milkUntil case final d? when !d.isBefore(farm.today))
                  t('herd.milk_until', {'date': formatDate(d)}),
                if (x.meatUntil case final d? when !d.isBefore(farm.today))
                  t('herd.meat_until', {'date': formatDate(d)}),
              ].where((s) => s.isNotEmpty).join('\n'),
            ),
            trailing: !(farm.mayRemove('vet_treatment'))
                ? null
                : IconButton(
                    tooltip: t('action.delete'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      final yes = await confirm(
                        context,
                        t('action.delete'),
                        t('herd.health.delete'),
                        t('action.delete'),
                      );
                      if (yes) farm.deleteTreating(x.id);
                    },
                  ),
          ),
      ]),
      if (farm.can('animal') && farm.can('animal_event'))
        box([
          head('herd.leave'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final kind in [AnimalKind.sale, AnimalKind.death])
                OutlinedButton(
                  onPressed: () async {
                    final done = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute<bool>(
                        builder: (_) =>
                            LeaveForm(farm: farm, animal: a, kind: kind),
                      ),
                    );
                    if (done == true && context.mounted) Navigator.pop(context);
                  },
                  child: Text(t('animal.kind.${kind.name}')),
                ),
            ],
          ),
        ], color: colors.surfaceContainerHigh),
    ];
  }
}

/// Who the animal is.
class AnimalDataForm extends StatefulWidget {
  const AnimalDataForm({
    super.key,
    required this.farm,
    required this.species,
    this.animal,
  });

  final Farm farm;
  final Species species;
  final Animal? animal;

  @override
  State<AnimalDataForm> createState() => _AnimalDataFormState();
}

class _AnimalDataFormState extends State<AnimalDataForm> {
  Animal? get old => widget.animal;
  late final bool _cattle = widget.species == Species.cattle;
  late final List<HerdKind> _kinds = [
    for (final k in HerdKind.values)
      if (k.species == widget.species) k,
  ];
  late HerdKind _kind = old?.kind ?? _kinds.first;
  late bool? _female = old?.female;
  late String _owner = old?.owner ?? '';
  late DateTime? _born = old?.born;
  late final _tag = TextEditingController(text: old?.tag);
  late final _name = TextEditingController(text: old?.name);
  late final _number = TextEditingController(text: '${old?.count ?? 1}');
  String? _error;

  @override
  void dispose() {
    _tag.dispose();
    _name.dispose();
    _number.dispose();
    super.dispose();
  }

  void _save() {
    final tag = cleanTag(_tag.text);
    if (tag.isEmpty) return setState(() => _error = t('error.required'));
    // the ear tag of cattle names the card, so it cannot be changed or repeated
    if (_cattle && old == null && widget.farm.animals.any((a) => a.id == tag)) {
      return setState(() => _error = t('herd.tag.taken'));
    }
    final female = _kind.female ?? _female;
    final base = old ?? Animal(id: _cattle ? tag : Store.newId(), kind: _kind);
    widget.farm.saveAnimal(
      base.change({
        'kind': _kind.name,
        'tag': tag,
        'name': _name.text.trim(),
        'female': female,
        'born': _born?.toIso8601String().substring(0, 10),
        'owner': _owner,
        'count': _kind.group ? int.tryParse(_number.text) ?? 1 : 1,
      }),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const FormFooter(),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t(old == null ? 'herd.animal.add' : 'herd.animal.edit')),
    ),
    body: PageBody(
      children: [
        DropdownButtonFormField<HerdKind>(
          initialValue: _kind,
          decoration: InputDecoration(labelText: t('herd.field.kind')),
          items: [
            for (final k in _kinds)
              DropdownMenuItem(
                value: k,
                child: Row(
                  children: [
                    FarmIcon(kindIcon(k)),
                    const SizedBox(width: 12),
                    Text(t('herd.kind.${k.name}')),
                  ],
                ),
              ),
          ],
          onChanged: (v) => setState(() => _kind = v!),
        ),
        gap,
        TextField(
          controller: _tag,
          enabled: !(_cattle && old != null),
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: t(
              widget.species == Species.pigs
                  ? 'herd.field.own_number'
                  : 'animal.tag',
            ),
            errorText: _error,
          ),
        ),
        gap,
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: t('herd.field.name')),
        ),
        gap,
        if (_kind.group) ...[
          TextField(
            controller: _number,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: t('animal.count')),
          ),
          gap,
        ],
        if (_kind.young) ...[
          SegmentedButton<bool>(
            emptySelectionAllowed: true,
            segments: [
              ButtonSegment(value: true, label: Text(t('animal.female'))),
              ButtonSegment(value: false, label: Text(t('animal.male'))),
            ],
            selected: {?_female},
            onSelectionChanged: (v) => setState(() => _female = v.firstOrNull),
          ),
          gap,
        ],
        if (widget.farm.presets('herd_owner').isNotEmpty) ...[
          DropdownButtonFormField<String>(
            initialValue: widget.farm.ownerName(_owner).isEmpty ? '' : _owner,
            decoration: InputDecoration(labelText: t('owner.field')),
            items: [
              DropdownMenuItem(value: '', child: Text(t('owner.mine'))),
              for (final o in widget.farm.presets('herd_owner'))
                DropdownMenuItem(value: o.id, child: Text(o.name)),
            ],
            onChanged: (v) => setState(() => _owner = v!),
          ),
          gap,
        ],
        DateField(
          label: t('herd.field.born'),
          value: _born,
          onChanged: (d) => setState(() => _born = d),
        ),
        gap,
        Text(t('herd.register_note')),
        gap,
        if (widget.farm.can('animal'))
          FilledButton(onPressed: _save, child: Text(t('action.save'))),
        if (old != null) ...[
          gap,
          if (widget.farm.mayRemove('animal'))
            OutlinedButton(
              onPressed: () async {
                final yes = await confirm(
                  context,
                  t('herd.card.delete'),
                  t('herd.card.delete.question'),
                  t('action.delete'),
                );
                if (!yes || !context.mounted) return;
                widget.farm.deleteAnimal(old!.id);
                Navigator.pop(context);
              },
              child: Text(t('herd.card.delete')),
            ),
        ],
      ],
    ),
  );
}

/// A treatment, filled from an earlier one or from the register of medicines.
class TreatingForm extends StatefulWidget {
  const TreatingForm({super.key, required this.farm, required this.animal});

  final Farm farm;
  final Animal animal;

  @override
  State<TreatingForm> createState() => _TreatingFormState();
}

class _TreatingFormState extends State<TreatingForm> {
  Animal get animal => widget.animal;
  late final bool _milked = animal.kind.species != Species.pigs;
  final _amount = TextEditingController();
  String _unit = 'ml';
  late final List<Treating> _earlier = widget.farm.treatings;
  late final List<Animal> _mates = [
    if (animal.place.startsWith('p'))
      for (final a in widget.farm.animals)
        if (a.id != animal.id &&
            a.goneEvent.isEmpty &&
            a.building == animal.building &&
            a.place == animal.place)
          a,
  ];
  late DateTime _date = widget.farm.today;
  final _what = TextEditingController();
  final _drug = TextEditingController();
  final _days = TextEditingController(text: '1');
  final _meat = TextEditingController();
  final _milk = TextEditingController();
  late final _vet = TextEditingController(
    text: _earlier.where((x) => x.vet.isNotEmpty).firstOrNull?.vet,
  );
  VetProduct? _product;
  bool _pen = false, _loading = false;
  String? _failure;

  @override
  void initState() {
    super.initState();
    // the names of medicines come from the register, so it is fetched at once
    if (vetRegister.isEmpty && fetchVetRegisterAtOnce) _download();
  }

  /// Common ailments of the species, after the ones written before.
  List<String> get _ailments => {
    ...suggestions(_earlier.map((x) => x.what)),
    ...t('herd.ailments.${animal.kind.species.name}').split('|'),
  }.toList();

  @override
  void dispose() {
    for (final c in [_what, _drug, _days, _meat, _milk, _vet, _amount]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Earlier treatments of the same species, one of each.
  List<Treating> get _templates {
    final ids = {
      for (final a in widget.farm.animals)
        if (a.kind.species == animal.kind.species) a.id,
    };
    final seen = <String, Treating>{};
    for (final x in _earlier) {
      if (ids.contains(x.animal)) {
        seen.putIfAbsent('${x.what}|${x.drug}', () => x);
      }
    }
    return seen.values.take(6).toList();
  }

  void _fill(Treating x) => setState(() {
    _what.text = x.what;
    _drug.text = x.drug;
    _days.text = '${x.days}';
    _meat.text = x.meatDays > 0 ? '${x.meatDays}' : '';
    _milk.text = x.milkHours > 0 ? '${x.milkHours}' : '';
    _product = null;
  });

  /// The medicine given before comes with its days, periods, unit and vet;
  /// the periods of the register win over the remembered ones.
  void _likeBefore(String drug) {
    final last = _earlier.where((x) => x.drug == drug.trim()).firstOrNull;
    if (last == null || drug.trim().isEmpty) return;
    setState(() {
      _days.text = '${last.days}';
      _meat.text = last.meatDays > 0 ? '${last.meatDays}' : '';
      _milk.text = last.milkHours > 0 ? '${last.milkHours}' : '';
      _unit = last.unit;
      if (_vet.text.trim().isEmpty) _vet.text = last.vet;
      if (_what.text.trim().isEmpty) _what.text = last.what;
    });
  }

  void _pick(String title) {
    _likeBefore(title);
    final product = vetRegister.where((p) => p.title == title).firstOrNull;
    if (product == null) return;
    final periods = product.periods(animal.kind.species);
    setState(() {
      _product = product;
      _meat.text = '${periods.meatDays ?? ''}';
      _milk.text = '${periods.milkHours ?? ''}';
    });
  }

  Future<void> _download() async {
    _loading = true;
    _failure = null;
    if (mounted) setState(() {});
    try {
      final dir = await getApplicationSupportDirectory();
      await updateVetRegister(dir.path);
    } catch (e) {
      _failure = t('herd.register.failed', {
        'error': e is UpdateException ? t(e.key, e.args) : e,
      });
    }
    if (mounted) setState(() => _loading = false);
  }

  int _int(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;

  Treating _entry(String animalId) => Treating(
    id: Store.newId(),
    animal: animalId,
    date: _date,
    what: _what.text.trim(),
    drug: _drug.text.trim(),
    days: _int(_days) < 1 ? 1 : _int(_days),
    meatDays: _int(_meat),
    milkHours: _milked ? _int(_milk) : 0,
    vet: _vet.text.trim(),
    amount: positive(_amount.text) ?? 0,
    unit: _unit,
  );

  void _save() {
    if (_what.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('herd.health.what_needed'))));
      return;
    }
    final farm = widget.farm;
    final saved = <String>[];
    final entry = _entry(animal.id);
    for (final a in [animal, if (_pen) ..._mates]) {
      // a virtual card of the register gets saved with its first entry
      farm.saveAnimal(a);
      final x = a.id == animal.id ? entry : _entry(a.id);
      farm.saveTreating(x);
      saved.add(x.id);
    }
    showSaved(
      context,
      title: '${animalLabel(animal)} · ${entry.what}',
      lines: [
        formatDate(entry.date),
        if (entry.drug.isNotEmpty) entry.drug,
        if (entry.milkUntil case final d?)
          t('herd.milk_until', {'date': formatDate(d)}),
        if (entry.meatUntil case final d?)
          t('herd.meat_until', {'date': formatDate(d)}),
      ],
      undo: farm.mayRemove('vet_treatment')
          ? () => saved.forEach(farm.deleteTreating)
          : null,
    );
  }

  Widget _numberField(TextEditingController c, String key) => TextField(
    controller: c,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(labelText: t(key)),
    onChanged: (_) => setState(() {}),
  );

  @override
  Widget build(BuildContext context) {
    final preview = _entry(animal.id);
    final lines = _product?.linesFor(animal.kind.species) ?? const [];
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('herd.health.add')),
      ),
      bottomNavigationBar: FormFooter(
        label: widget.farm.can('vet_treatment') ? t('herd.health.save') : null,
        onPressed: _save,
      ),
      body: PageBody(
        children: [
          Text(
            '${animalLabel(animal)} · ${shortTag(animal.tag)} · '
            '${placeLabel(animal.place)}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          gap,
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final a in _ailments.take(5))
                ChoiceChip(
                  label: Text(a),
                  selected: _what.text == a,
                  onSelected: (_) => setState(() => _what.text = a),
                ),
            ],
          ),
          gap,
          if (_templates.isNotEmpty) ...[
            Text(t('herd.health.templates')),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final x in _templates)
                  ActionChip(
                    label: Text(
                      [x.what, x.drug].where((s) => s.isNotEmpty).join(' · '),
                    ),
                    onPressed: () => _fill(x),
                  ),
              ],
            ),
            gap,
          ],
          DateField(
            label: t('herd.health.date'),
            value: _date,
            clearable: false,
            onChanged: (d) => setState(() => _date = d!),
          ),
          gap,
          SuggestField(
            controller: _what,
            label: t('herd.health.what'),
            options: _ailments,
          ),
          gap,
          SuggestField(
            controller: _drug,
            label: t('herd.health.drug'),
            options: {
              ...suggestions(_earlier.map((x) => x.drug)),
              ...widget.farm.stockNames(Category.medicine),
            }.toList(),
            search: (typed) => typed.length < 2
                ? const []
                : [
                    for (final p
                        in vetRegister
                            .where(
                              (p) =>
                                  p.matches(typed) &&
                                  p.linesFor(animal.kind.species).isNotEmpty,
                            )
                            .take(30))
                      p.title,
                  ],
            onChanged: _pick,
          ),
          if (_loading) ...[
            const LinearProgressIndicator(),
            Text(t('herd.register.loading')),
          ] else
            TextButton.icon(
              onPressed: _download,
              icon: const Icon(Icons.download),
              label: Text(
                vetRegisterDate == null
                    ? t('herd.register.get')
                    : t('herd.register.refresh', {
                        'date': formatDate(vetRegisterDate!),
                      }),
              ),
            ),
          if (!_loading && vetRegister.isNotEmpty)
            Text(t('herd.register.hint')),
          if (_failure case final message?) Text(message),
          if (_product case final product?)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  [
                    '${product.title}, ${product.form}',
                    for (final w in lines)
                      '${w.route} · ${w.animal} · ${w.tissue}: ${w.time}',
                    t('herd.register.check'),
                  ].join('\n'),
                ),
              ),
            ),
          gap,
          _numberField(_days, 'herd.health.days'),
          gap,
          _numberField(_meat, 'herd.health.meat'),
          gap,
          if (_milked) ...[_numberField(_milk, 'herd.health.milk'), gap],
          NumberStep(controller: _amount, label: t('herd.health.amount')),
          Text(t('herd.health.amount_hint')),
          gap,
          DropdownButtonFormField<String>(
            initialValue: _unit,
            decoration: InputDecoration(labelText: t('treatment.unit')),
            items: [
              for (final u in ['ml', 'l', 'g', 'kg', 'pcs'])
                DropdownMenuItem(value: u, child: Text(t('unit.$u'))),
            ],
            onChanged: (v) => setState(() => _unit = v!),
          ),
          gap,
          SuggestField(
            controller: _vet,
            label: t('herd.health.vet'),
            capitalization: TextCapitalization.words,
            options: suggestions(_earlier.map((x) => x.vet)),
          ),
          if (_mates.isNotEmpty)
            CheckboxListTile(
              title: Text(t('herd.health.pen', {'count': _mates.length})),
              value: _pen,
              onChanged: (v) => setState(() => _pen = v!),
            ),
          if (preview.milkUntil != null || preview.meatUntil != null)
            Card(
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (key, until) in [
                      ('herd.milk_until', preview.milkUntil),
                      ('herd.meat_until', preview.meatUntil),
                    ])
                      if (until != null)
                        Text(
                          t(key, {'date': formatDate(until)}),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A sale or a death, written into the register of animals.
class LeaveForm extends StatefulWidget {
  const LeaveForm({
    super.key,
    required this.farm,
    required this.animal,
    required this.kind,
  });

  final Farm farm;
  final Animal animal;
  final AnimalKind kind;

  @override
  State<LeaveForm> createState() => _LeaveFormState();
}

class _LeaveFormState extends State<LeaveForm> {
  Animal get animal => widget.animal;
  late DateTime _date = widget.farm.today;
  late AnimalKind _kind = widget.kind;
  late final _count = TextEditingController(text: '${animal.count}');
  final _note = TextEditingController();

  @override
  void dispose() {
    _count.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final until = _kind == AnimalKind.death
        ? null
        : widget.farm.withdrawalUntil(animal.id, _date);
    if (until != null &&
        !await confirm(
          context,
          t('withdraw.title'),
          t('withdraw.text', {'date': formatDate(until)}),
          t('withdraw.anyway'),
        )) {
      return;
    }
    if (!mounted) return;
    // pigs are counted by number, the others are known by their ear tags
    final tagged = animal.kind.species != Species.pigs;
    final typed = int.tryParse(_count.text.trim()) ?? animal.count;
    widget.farm.removeAnimal(
      animal,
      AnimalEvent(
        id: Store.newId(),
        species: animal.kind.species,
        kind: _kind,
        date: _date,
        tag: tagged ? animal.tag : '',
        count: animal.kind.group ? typed.clamp(1, animal.count) : 1,
        note: _note.text.trim(),
      ),
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final sale = _kind == AnimalKind.sale;
    final reportBy = AnimalEvent(
      id: '',
      species: animal.kind.species,
      kind: _kind,
      date: _date,
    ).reportBy;
    final until = [
      for (final x in widget.farm.treatings)
        if (x.animal == animal.id)
          if (x.meatUntil case final d? when !d.isBefore(_date)) d,
    ]..sort();
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('animal.kind.${_kind.name}')),
      ),
      bottomNavigationBar: FormFooter(
        label: widget.farm.can('animal_event') && widget.farm.can('animal')
            ? t('action.save')
            : null,
        onPressed: _save,
      ),
      body: PageBody(
        children: [
          Text(
            '${animalLabel(animal)} · ${animal.tag}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(t('leave.gone')),
          gap,
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final k in [
                AnimalKind.sale,
                AnimalKind.death,
                AnimalKind.slaughter,
              ])
                ChoiceChip(
                  label: Text(t('animal.kind.${k.name}')),
                  selected: _kind == k,
                  onSelected: (_) => setState(() => _kind = k),
                ),
            ],
          ),
          if (_kind != AnimalKind.death && until.isNotEmpty)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.warning_amber),
                title: Text(
                  t('herd.sale.warning', {'date': formatDate(until.last)}),
                ),
              ),
            ),
          gap,
          DateField(
            label: t('animal.date'),
            value: _date,
            clearable: false,
            onChanged: (d) => setState(() => _date = d!),
          ),
          gap,
          if (animal.kind.group) ...[
            TextField(
              controller: _count,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: t('animal.count')),
            ),
            gap,
          ],
          SuggestField(
            controller: _note,
            label: t(sale ? 'herd.sale.note' : 'herd.death.note'),
            options: suggestions([
              for (final e in widget.farm.animalEvents)
                if (e.kind == _kind) e.note,
            ]),
          ),
          gap,
          if (reportBy != null)
            Card(
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: ListTile(
                title: Text(t('leave.report', {'date': formatDate(reportBy)})),
              ),
            ),
        ],
      ),
    );
  }
}
