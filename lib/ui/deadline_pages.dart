import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/autofill.dart';
import '../domain/deadlines.dart';
import '../domain/models.dart';
import '../domain/schemes.dart';
import '../l10n/strings.dart';
import 'fields_page.dart';
import 'stage.dart';
import 'widgets.dart';
import 'kit.dart';

void _open(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

/// How many dates fall within the next 30 days.
int soon(Farm farm) {
  final t = farm.today;
  final today = DateTime(t.year, t.month, t.day);
  final limit = DateTime(t.year, t.month, t.day + 30);
  return farm.dueDates
      .where((d) => !d.date.isBefore(today) && !d.date.isAfter(limit))
      .length;
}

class DeadlinesPage extends StatelessWidget {
  const DeadlinesPage({super.key, required this.farm});

  final Farm farm;

  Widget _card(BuildContext context, Deadline d) {
    final now = farm.today;
    final days = DateTime.utc(
      d.date.year,
      d.date.month,
      d.date.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    final colors = Theme.of(context).colorScheme;
    final urgent = days >= 0 && days <= 3;
    return Card(
      shape: urgent
          ? RoundedRectangleBorder(
              side: BorderSide(color: colors.tertiary, width: 2.5),
              borderRadius: BorderRadius.circular(16),
            )
          : null,
      child: ListTile(
        leading: Icon(
          days < 0
              ? Icons.history
              : d.key == 'due.pay'
              ? Icons.receipt_long
              : d.key.startsWith('due.herd_') || d.key == 'due.report'
              ? Icons.pets
              : Icons.event,
        ),
        title: Text(
          t(d.key, d.args),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(formatDate(d.date)),
        trailing: Text(
          days < 0
              ? t('due.passed')
              : days == 0
              ? t('due.today')
              : t('due.days', {'days': days}),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final all = farm.dueDates;
      var filter = 'all';
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('due.title')),
        ),
        bottomNavigationBar: Navigator.canPop(context)
            ? const FormFooter()
            : null,
        body: PageBody(
          children: [
            FilledButton(
              onPressed: () => _open(context, SchemesPage(farm: farm)),
              child: Text(t('scheme.title')),
            ),
            gap,
            OutlinedButton(
              onPressed: () => _open(context, CertificatesPage(farm: farm)),
              child: Text(t('cert.title')),
            ),
            gap,
            Explain(children: [Text(t('due.note'))]),
            gap,
            Text(
              farm.schedule == null
                  ? t('calls.none')
                  : t('calls.from', {
                      'date': formatDate(farm.schedule!.fetched),
                    }),
            ),
            if (farm.scheduleError != null)
              Text(
                t('calls.error', {'error': farm.scheduleError!}),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            for (final m in farm.schedule?.moved ?? const [])
              Card(
                child: ListTile(
                  leading: const Icon(Icons.update),
                  title: Text(m.name),
                  subtitle: Text(
                    t('calls.moved', {
                      'was': formatDate(m.was),
                      'now': formatDate(m.now),
                    }),
                  ),
                ),
              ),
            TextButton(
              onPressed: farm.scheduleBusy
                  ? null
                  : () => farm.refreshSchedule(force: true),
              child: Text(
                t(farm.scheduleBusy ? 'calls.busy' : 'calls.refresh'),
              ),
            ),
            gap,
            StatefulBuilder(
              builder: (context, set) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final f in [
                        'all',
                        'soon',
                        'fields',
                        'animals',
                        'machines',
                        'passed',
                      ])
                        ChoiceChip(
                          label: Text(t('due.filter.$f')),
                          selected: filter == f,
                          onSelected: (_) => set(() => filter = f),
                        ),
                    ],
                  ),
                  gap,
                  if (!all.any((d) => inFilter(d, filter, farm.today)))
                    Text(t('due.filter.empty'), textAlign: TextAlign.center),
                  for (final d in all)
                    if (inFilter(d, filter, farm.today)) _card(context, d),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// The filters of the list of deadlines, by the keys of their texts.
bool inFilter(Deadline d, String filter, DateTime today) {
  final days = DateTime.utc(
    d.date.year,
    d.date.month,
    d.date.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  bool starts(List<String> prefixes) => prefixes.any(d.key.startsWith);
  final animals = starts(['due.herd_', 'due.report', 'due.census', 'due.dose']);
  final machines = starts([
    'due.sprayer',
    'due.newSprayer',
    'due.training',
    'due.inspection',
    'due.insurance',
    'due.service',
  ]);
  return switch (filter) {
    'soon' => days >= 0 && days <= 14,
    'passed' => days < 0,
    'animals' => animals,
    'machines' => machines,
    'fields' => !animals && !machines,
    _ => true,
  };
}

/// What each parcel is declared for in the chosen season.
class SchemesPage extends StatelessWidget {
  const SchemesPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final declared = {
        for (final d in farm.declarations)
          if (d.season == farm.season) d.parcelId: d.schemes,
      };
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('scheme.title')),
        ),
        body: PageBody(
          children: [
            SeasonPicker(farm: farm),
            Explain(children: [Text(t('scheme.note'))]),
            gap,
            _SchemeSummary(farm: farm, declared: declared),
            if (farm.parcels.isEmpty)
              Text(t('fields.empty'), textAlign: TextAlign.center),
            for (final p in farm.parcels)
              Card(
                child: ListTile(
                  title: Text(t('parcel.title', {'number': p.number})),
                  subtitle: Text(
                    (declared[p.id] ?? const <EcoScheme>{}).isEmpty
                        ? t('scheme.none')
                        : [
                            for (final s in declared[p.id]!)
                              t('scheme.${s.name}'),
                          ].join('\n'),
                  ),
                  onTap: () => _open(
                    context,
                    DeclarationForm(
                      farm: farm,
                      declaration: Declaration(
                        season: farm.season,
                        parcelId: p.id,
                        schemes: declared[p.id] ?? const {},
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class DeclarationForm extends StatefulWidget {
  const DeclarationForm({
    super.key,
    required this.farm,
    required this.declaration,
  });

  final Farm farm;
  final Declaration declaration;

  @override
  State<DeclarationForm> createState() => _DeclarationFormState();
}

class _DeclarationFormState extends State<DeclarationForm> {
  late final _chosen = {...widget.declaration.schemes};

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const FormFooter(),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t('scheme.title')),
    ),
    body: PageBody(
      children: [
        for (final s in EcoScheme.values)
          CheckboxListTile(
            title: Text(t('scheme.${s.name}')),
            subtitle: Text(t('scheme.${s.name}.rules')),
            value: _chosen.contains(s),
            onChanged: (v) =>
                setState(() => v! ? _chosen.add(s) : _chosen.remove(s)),
          ),
        gap,
        if (widget.farm.can('declaration'))
          FilledButton(
            onPressed: () {
              widget.farm.saveDeclaration(
                Declaration(
                  season: widget.declaration.season,
                  parcelId: widget.declaration.parcelId,
                  schemes: _chosen,
                ),
              );
              Navigator.pop(context);
            },
            child: Text(t('action.save')),
          ),
      ],
    ),
  );
}

class CertificatesPage extends StatelessWidget {
  const CertificatesPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) => Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('cert.title')),
      ),
      body: PageBody(
        children: [
          if (farm.can('certificate'))
            FilledButton(
              onPressed: () => _open(context, CertificateForm(farm: farm)),
              child: Text(t('cert.add')),
            ),
          gap,
          for (final c in farm.certificates)
            Card(
              child: ListTile(
                title: Text(
                  [
                    t('cert.${c.kind.name}'),
                    if (c.name.isNotEmpty) c.name,
                  ].join(' · '),
                ),
                subtitle: Text(t('cert.due', {'date': formatDate(c.due)})),
                onTap: () =>
                    _open(context, CertificateForm(farm: farm, certificate: c)),
              ),
            ),
        ],
      ),
    ),
  );
}

class CertificateForm extends StatefulWidget {
  const CertificateForm({super.key, required this.farm, this.certificate});

  final Farm farm;
  final Certificate? certificate;

  @override
  State<CertificateForm> createState() => _CertificateFormState();
}

class _CertificateFormState extends State<CertificateForm> {
  late final old = widget.certificate;
  late CertificateKind _kind = old?.kind ?? CertificateKind.sprayer;
  late DateTime _date = old?.date ?? widget.farm.today;
  late final _name = TextEditingController(text: old?.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const FormFooter(),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t('cert.add')),
    ),
    body: PageBody(
      children: [
        DropdownButtonFormField<CertificateKind>(
          initialValue: _kind,
          isExpanded: true,
          decoration: InputDecoration(labelText: t('cert.kind')),
          items: [
            for (final k in CertificateKind.values)
              DropdownMenuItem(value: k, child: Text(t('cert.${k.name}'))),
          ],
          onChanged: (v) => setState(() => _kind = v!),
        ),
        gap,
        DateField(
          label: t('cert.date.${_kind.name}'),
          value: _date,
          clearable: false,
          onChanged: (d) => setState(() => _date = d!),
        ),
        gap,
        SuggestField(
          controller: _name,
          label: t('cert.name'),
          capitalization: TextCapitalization.words,
          options: suggestions([
            ...widget.farm.certificates.map((c) => c.name),
            for (final c in widget.farm.crops)
              ...widget.farm.worksOf(c.id).map((w) => w.worker),
          ]),
        ),
        gap,
        if (widget.farm.can('certificate'))
          FilledButton(
            onPressed: () {
              widget.farm.saveCertificate(
                Certificate(
                  id: old?.id ?? Store.newId(),
                  kind: _kind,
                  date: _date,
                  name: _name.text.trim(),
                ),
              );
              Navigator.pop(context);
            },
            child: Text(t('action.save')),
          ),
        if (old != null) ...[
          gap,
          if (widget.farm.mayRemove('certificate'))
            OutlinedButton(
              onPressed: () async {
                final yes = await confirm(
                  context,
                  t('action.delete'),
                  t('cert.confirm_delete'),
                  t('action.delete'),
                );
                if (!yes || !context.mounted) return;
                widget.farm.deleteCertificate(old!.id);
                Navigator.pop(context);
              },
              child: Text(t('action.delete')),
            ),
        ],
      ],
    ),
  );
}

/// How much of the land is declared for each eco-scheme this season.
class _SchemeSummary extends StatelessWidget {
  const _SchemeSummary({required this.farm, required this.declared});

  final Farm farm;
  final Map<String, Set<EcoScheme>> declared;

  @override
  Widget build(BuildContext context) {
    final totals = <EcoScheme, (int, int)>{}; // parcels and ares
    for (final p in farm.parcels) {
      for (final s in declared[p.id] ?? const <EcoScheme>{}) {
        final (count, area) = totals[s] ?? (0, 0);
        totals[s] = (count + 1, area + p.area);
      }
    }
    if (totals.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Text(
              t('scheme.summary'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final e in totals.entries)
              Text(
                t('scheme.summary.line', {
                  'name': t('scheme.${e.key.name}'),
                  'count': e.value.$1,
                  'area': formatHectares(e.value.$2),
                }),
              ),
          ],
        ),
      ),
    );
  }
}
