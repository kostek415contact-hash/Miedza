part of 'animal_card.dart';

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
