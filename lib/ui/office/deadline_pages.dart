import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/core/store.dart';
import '../../domain/records/autofill.dart';
import '../../domain/office/deadlines.dart';
import '../../domain/fields/models.dart';
import '../../domain/office/schemes.dart';
import '../../l10n/strings.dart';
import '../fields/fields_page.dart';
import '../common/stage.dart';
import '../common/widgets.dart';
import '../common/kit.dart';
import '../common/mock.dart';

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

  int _days(Deadline d) {
    final now = farm.today;
    return DateTime.utc(
      d.date.year,
      d.date.month,
      d.date.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  }

  Widget _card(Deadline d) {
    final days = _days(d);
    return InfoCard(
      title: t(d.key, d.args),
      sub: formatDate(d.date),
      trailing: days < 0
          ? t('due.passed')
          : days == 0
          ? t('due.today')
          : days == 1
          ? t('due.tomorrow')
          : t('due.in', {'days': days}),
      warn: days >= 0 && days <= 3,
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
            StatefulBuilder(
              builder: (context, set) {
                final shown = [
                  for (final d in all)
                    if (inFilter(d, filter, farm.today)) d,
                ];
                Widget chip(String f, String label) => ChoiceChip(
                  label: Text(t(label)),
                  showCheckmark: false,
                  selected: filter == f,
                  onSelected: (_) => set(() => filter = f),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TourMark(
                      'due.filter',
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          chip('soon', 'due.filter.14'),
                          chip('all', 'due.filter.all'),
                          chip('passed', 'due.filter.passed'),
                        ],
                      ),
                    ),
                    if (shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          t('due.filter.empty'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    for (final (title, group) in [
                      ('due.filter.passed', shown.where((d) => _days(d) < 0)),
                      (
                        'due.week',
                        shown.where((d) => _days(d) >= 0 && _days(d) <= 7),
                      ),
                      ('due.later', shown.where((d) => _days(d) > 7)),
                    ])
                      if (group.isNotEmpty) ...[
                        Head(t(title)),
                        for (final d in group)
                          d == shown.first
                              ? TourMark('due.list', child: _card(d))
                              : _card(d),
                      ],
                    TourMark(
                      'due.links',
                      child: LinkRow(
                        label: t('due.my_schemes'),
                        onTap: () => _open(context, SchemesPage(farm: farm)),
                      ),
                    ),
                    LinkRow(
                      label: t('due.my_gear'),
                      onTap: () => _open(context, CertificatesPage(farm: farm)),
                    ),
                    Fold(
                      title: t('due.more_filters'),
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            chip('fields', 'due.filter.fields'),
                            chip('animals', 'due.filter.animals'),
                            chip('machines', 'due.filter.machines'),
                          ],
                        ),
                        gap,
                        Text(t('due.note')),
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
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        for (final m in farm.schedule?.moved ?? const [])
                          InfoCard(
                            title: m.name,
                            sub: t('calls.moved', {
                              'was': formatDate(m.was),
                              'now': formatDate(m.now),
                            }),
                          ),
                        TextButton(
                          onPressed: farm.scheduleBusy
                              ? null
                              : () => farm.refreshSchedule(force: true),
                          child: Text(
                            t(
                              farm.scheduleBusy
                                  ? 'calls.busy'
                                  : 'calls.refresh',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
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
