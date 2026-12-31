part of 'animal_card.dart';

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
