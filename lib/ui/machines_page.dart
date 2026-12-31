import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/autofill.dart';
import '../domain/business.dart';
import '../l10n/strings.dart';
import 'documents_page.dart';
import 'stage.dart';
import 'widgets.dart';

class MachinesPage extends StatelessWidget {
  const MachinesPage({super.key, required this.farm});

  final Farm farm;

  void _open(BuildContext context, [Machine? machine]) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => MachineForm(farm: farm, machine: machine),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final machines = farm.machines;
      final soon = farm.today.add(const Duration(days: 30));
      final error = Theme.of(context).colorScheme.tertiary;
      // the newest line of any machine's book of repairs
      ({DateTime date, String text, String machine})? last;
      for (final m in machines) {
        for (final e in m.log) {
          if (last == null || e.date.isAfter(last.date)) {
            last = (date: e.date, text: e.text, machine: m.name);
          }
        }
      }
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('machine.title')),
        ),
        body: PageBody(
          children: [
            if (machines.isEmpty)
              Text(t('machine.empty'), textAlign: TextAlign.center),
            for (final m in machines)
              Card(
                shape:
                    [
                      m.inspection,
                      m.insurance,
                      m.service,
                    ].any((d) => d != null && d.isBefore(soon))
                    ? RoundedRectangleBorder(
                        side: BorderSide(color: error, width: 2.5),
                        borderRadius: BorderRadius.circular(16),
                      )
                    : null,
                child: ListTile(
                  leading: const Icon(Icons.agriculture),
                  title: Text(m.name),
                  subtitle: Text(
                    [
                      if (m.plate.isNotEmpty) m.plate,
                      for (final (date, key) in [
                        (m.inspection, 'machine.inspection'),
                        (m.insurance, 'machine.insurance'),
                        (m.service, 'machine.service'),
                      ])
                        if (date != null) '${t(key)}: ${formatDate(date)}',
                    ].join('\n'),
                  ),
                  onTap: () => _open(context, m),
                ),
              ),
            if (last != null)
              Card(
                child: ListTile(
                  title: Text(t('machine.last')),
                  subtitle: Text(
                    '${last.machine}: ${last.text}, ${formatDate(last.date)}',
                  ),
                ),
              ),
          ],
        ),
        bottomNavigationBar: FormFooter(
          label: farm.can('machine') ? t('machine.add') : null,
          onPressed: () => _open(context),
          back: Navigator.canPop(context),
        ),
      );
    },
  );
}

class MachineForm extends StatefulWidget {
  const MachineForm({super.key, required this.farm, this.machine});

  final Farm farm;
  final Machine? machine;

  @override
  State<MachineForm> createState() => _MachineFormState();
}

class _MachineFormState extends State<MachineForm> {
  late final _name = TextEditingController(text: widget.machine?.name);
  late final _plate = TextEditingController(text: widget.machine?.plate);
  late var _inspection = widget.machine?.inspection;
  late var _insurance = widget.machine?.insurance;
  late var _service = widget.machine?.service;
  late final _log = [...?widget.machine?.log];
  final _entry = TextEditingController();
  String? _nameError;

  /// What was done before, on this machine first, then the usual jobs.
  List<String> get _jobs => [
    ...suggestions(_log.map((e) => e.text)),
    ...suggestions([
      for (final m in widget.farm.machines)
        for (final e in m.log) e.text,
    ]),
    for (var i = 1; i <= 12; i++) t('suggest.repair.$i'),
  ];

  @override
  void dispose() {
    _name.dispose();
    _plate.dispose();
    _entry.dispose();
    super.dispose();
  }

  void _addEntry() {
    final text = _entry.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _log.insert(0, (date: widget.farm.today, text: text));
      _entry.clear();
    });
    // the list of suggestions would cover the new entry
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _save() {
    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = t('error.required'));
      return;
    }
    // a description still in the field is not lost
    _addEntry();
    widget.farm.saveMachine(
      Machine(
        id: widget.machine?.id ?? Store.newId(),
        name: _name.text.trim(),
        plate: _plate.text.trim(),
        inspection: _inspection,
        insurance: _insurance,
        service: _service,
        log: _log,
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final yes = await confirm(
      context,
      t('action.delete'),
      t('machine.confirm_delete'),
      t('action.delete'),
    );
    if (!yes || !mounted) return;
    widget.farm.deleteMachine(widget.machine!.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final costs = [
      for (final p in widget.farm.papers)
        if (!p.sale)
          for (final l in p.lines)
            if (l.machineId == widget.machine?.id && l.machineId.isNotEmpty)
              (p.date, l),
    ];
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t(widget.machine == null ? 'machine.add' : 'machine.edit')),
      ),
      body: PageBody(
        children: [
          SuggestField(
            controller: _name,
            label: t('machine.name'),
            error: _nameError,
            options: [for (var i = 1; i <= 12; i++) t('suggest.machine.$i')],
          ),
          gap,
          TextField(
            controller: _plate,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(labelText: t('machine.plate')),
          ),
          gap,
          DateField(
            label: t('machine.inspection'),
            value: _inspection,
            onChanged: (d) => setState(() => _inspection = d),
          ),
          gap,
          DateField(
            label: t('machine.insurance'),
            value: _insurance,
            onChanged: (d) => setState(() => _insurance = d),
          ),
          gap,
          DateField(
            label: t('machine.service'),
            value: _service,
            onChanged: (d) => setState(() => _service = d),
          ),
          gap,
          SuggestField(
            controller: _entry,
            label: t('machine.entry'),
            options: _jobs,
            onSubmitted: (_) => _addEntry(),
            suffix: IconButton(
              tooltip: t('machine.add_entry'),
              icon: const Icon(Icons.add),
              onPressed: _addEntry,
            ),
          ),
          for (final (i, e) in _log.indexed)
            ListTile(
              title: Text(e.text),
              subtitle: Text(formatDate(e.date)),
              trailing: IconButton(
                tooltip: t('action.delete'),
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _log.removeAt(i)),
              ),
            ),
          if (costs.isNotEmpty) ...[
            gap,
            Text(
              t('machine.costs', {
                'total': formatMoney(costs.fold(0, (s, c) => s + c.$2.value)),
              }),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final (date, l) in costs)
              ListTile(
                title: Text(l.name),
                subtitle: Text(formatDate(date)),
                trailing: Text(formatMoney(l.value)),
              ),
          ],
          gap,
          if (widget.farm.can('machine'))
            FilledButton(onPressed: _save, child: Text(t('action.save'))),
          if (widget.machine != null) ...[
            gap,
            if (widget.farm.mayRemove('machine'))
              TextButton(onPressed: _delete, child: Text(t('action.delete'))),
          ],
        ],
      ),
    );
  }
}
