import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/deadlines.dart';
import '../domain/schemes.dart';
import '../l10n/strings.dart';
import 'fields_page.dart';
import 'widgets.dart';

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
    return Card(
      child: ListTile(
        leading: Icon(
          days < 0
              ? Icons.history
              : days <= 14
              ? Icons.warning_amber
              : Icons.event,
        ),
        title: Text(t(d.key, d.args)),
        subtitle: Text(
          '${formatDate(d.date)} · '
          '${days < 0
              ? t('due.passed')
              : days == 0
              ? t('due.today')
              : t('due.days', {'days': days})}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final all = farm.dueDates;
      return Scaffold(
        appBar: AppBar(title: Text(t('due.title'))),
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
            for (final d in all) _card(context, d),
          ],
        ),
      );
    },
  );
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
        appBar: AppBar(title: Text(t('scheme.title'))),
        body: PageBody(
          children: [
            SeasonPicker(farm: farm),
            Text(t('scheme.note')),
            gap,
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
    appBar: AppBar(title: Text(t('scheme.title'))),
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
      appBar: AppBar(title: Text(t('cert.title'))),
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
    appBar: AppBar(title: Text(t('cert.add'))),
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
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: t('cert.name')),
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
