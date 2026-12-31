import 'package:material_ui/material_ui.dart';

import '../../data/core/duties.dart';
import '../../data/core/farm.dart';
import '../../data/core/store.dart';
import '../../domain/office/duties.dart';
import '../../domain/fields/models.dart';
import '../../domain/records/treatment.dart';
import '../../l10n/strings.dart';
import '../common/links.dart';
import '../records/records_page.dart';
import '../records/treatment_form.dart';
import '../common/widgets.dart';
import '../common/stage.dart';
import '../common/mock.dart';

String _number(double v) => v == v.roundToDouble()
    ? '${v.round()}'
    : v.toStringAsFixed(2).replaceAll('.', ',');

double? _parse(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

Widget _head(BuildContext context, String key) => Padding(
  padding: const EdgeInsets.only(top: 16, bottom: 6),
  child: Text(t(key), style: Theme.of(context).textTheme.titleLarge),
);

/// A number kept in the settings, with what the app worked out as a start.
class _Field extends StatefulWidget {
  const _Field(this.label, this.value, this.onChanged);

  final String label;
  final double value;
  final ValueChanged<double?> onChanged;

  @override
  State<_Field> createState() => _FieldState();
}

class _FieldState extends State<_Field> {
  late final _text = TextEditingController(text: _number(widget.value));

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: TextField(
      controller: _text,
      keyboardType: decimalKeyboard,
      inputFormatters: decimalInput,
      decoration: InputDecoration(labelText: widget.label),
      // empty goes back to what follows from the records
      onChanged: (v) => widget.onChanged(_parse(v)),
    ),
  );
}

/// The refund of the excise, the regular payments and the insurance.
class MoneyDutiesPage extends StatelessWidget {
  const MoneyDutiesPage({super.key, required this.farm});

  final Farm farm;

  List<Widget> _excise(BuildContext context) {
    final round = nextExciseRound(farm.today);
    final limit = exciseLimit(farm.farmland, farm.grazingUnits, farm.pigCount);
    final bought = farm.fuelBought(round.from, round.to);
    // August gets what February of the same year has left
    final earlier = round.round == 2 ? exciseRound(round.year, 1) : null;
    final used = earlier == null
        ? 0.0
        : exciseLitres(farm.fuelBought(earlier.from, earlier.to), limit, 0);
    final litres = exciseLitres(bought, limit, used);
    final sent = 'excise-${round.year}-${round.round}';
    return [
      _head(context, 'duty.excise'),
      Text(
        t('duty.excise.when', {
          'opens': formatDate(round.opens),
          'closes': formatDate(round.closes),
          'from': formatDate(round.from),
          'to': formatDate(round.to),
        }),
      ),
      _Field(t('duty.excise.ha'), farm.farmland, (v) => farm.setDuty('ha', v)),
      _Field(
        t('duty.excise.djp'),
        farm.grazingUnits,
        (v) => farm.setDuty('djp', v),
      ),
      _Field(
        t('duty.excise.pigs'),
        farm.pigCount,
        (v) => farm.setDuty('pigs', v),
      ),
      _Field(
        t('duty.excise.rate'),
        farm.exciseRateSet,
        (v) => farm.setDuty('rate', v),
      ),
      gap,
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t('duty.excise.sum', {
                  'money': (litres * farm.exciseRateSet)
                      .toStringAsFixed(2)
                      .replaceAll('.', ','),
                  'litres': _number(litres),
                }),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text(
                t('duty.excise.detail', {
                  'bought': _number(bought),
                  'limit': _number(limit),
                  'used': _number(used),
                }),
              ),
            ],
          ),
        ),
      ),
      CheckboxListTile(
        title: Text(t('duty.excise.sent')),
        value: farm.doneDuties.contains(sent),
        onChanged: (v) => farm.setDone(sent, v!),
      ),
      Text(t('duty.excise.note'), style: Theme.of(context).textTheme.bodySmall),
    ];
  }

  List<Widget> _payments(BuildContext context) {
    final done = farm.doneDuties;
    final today = farm.today;
    final next = [
      for (final year in [today.year, today.year + 1])
        for (final p in payments(year, krus: farm.paysKrus, tax: farm.paysTax))
          if (!p.date.isBefore(DateTime(today.year, today.month - 2))) p,
    ]..sort((a, b) => a.date.compareTo(b.date));
    return [
      _head(context, 'duty.payments'),
      SwitchListTile(
        title: Text(t('duty.pays.krus')),
        value: farm.paysKrus,
        onChanged: (v) => farm.setDuty('krus', v),
      ),
      SwitchListTile(
        title: Text(t('duty.pays.tax')),
        value: farm.paysTax,
        onChanged: (v) => farm.setDuty('tax', v),
      ),
      for (final p in next.take(6))
        CheckboxListTile(
          title: Text(t('due.${p.key}', {'number': p.number})),
          subtitle: Text(
            '${formatDate(p.date)} · '
            '${t(done.contains(p.id) ? 'duty.paid' : 'duty.unpaid')}',
          ),
          value: done.contains(p.id),
          onChanged: (v) => farm.setDone(p.id, v!),
        ),
    ];
  }

  Future<void> _policy(BuildContext context, [Policy? old]) async {
    final result = await showDialog<Policy>(
      context: context,
      builder: (_) => _PolicyDialog(
        today: farm.today,
        old: old,
        before: farm.policies,
        cropArea: farm.insured.$2,
      ),
    );
    if (result != null) farm.savePolicy(result);
  }

  List<Widget> _insurance(BuildContext context) {
    final (covered, sown) = farm.insured;
    final enough = covered * 2 >= sown;
    return [
      _head(context, 'duty.insurance'),
      Text(
        t('duty.insurance.cover', {
          'covered': formatHectares(covered),
          'sown': formatHectares(sown),
          'share': sown == 0 ? 0 : (covered * 100 / sown).round(),
        }),
        style: enough
            ? null
            : TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      Text(
        t('duty.insurance.note'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      for (final p in farm.policies)
        Card(
          child: ListTile(
            title: Text(p.name),
            subtitle: Text(
              [
                t('duty.policy.${p.kind}'),
                t('duty.policy.until', {'date': formatDate(p.until)}),
                if (p.area > 0) '${formatHectares(p.area)} ha',
              ].join(' · '),
            ),
            onTap: () => _policy(context, p),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: t('duty.policy.delete'),
              onPressed: () async {
                final yes = await confirm(
                  context,
                  t('duty.policy.delete'),
                  p.name,
                  t('duty.policy.delete'),
                );
                if (yes) farm.deletePreset(p.id);
              },
            ),
          ),
        ),
      OutlinedButton.icon(
        icon: const Icon(Icons.add),
        label: Text(t('duty.policy.add')),
        onPressed: () => _policy(context),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) => Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('duty.money')),
      ),
      body: PageBody(
        children: [
          ..._excise(context),
          ..._payments(context),
          ..._insurance(context),
        ],
      ),
    ),
  );
}

class _PolicyDialog extends StatefulWidget {
  const _PolicyDialog({
    required this.today,
    required this.before,
    required this.cropArea,
    this.old,
  });

  final DateTime today;
  final Policy? old;

  /// Earlier policies and the area of crops, to fill a new one.
  final List<Policy> before;
  final int cropArea;

  @override
  State<_PolicyDialog> createState() => _PolicyState();
}

class _PolicyState extends State<_PolicyDialog> {
  late final _name = TextEditingController(text: widget.old?.name);
  late final _area = TextEditingController(
    text: (widget.old?.area ?? 0) > 0 ? formatHectares(widget.old!.area) : '',
  );
  late var _kind = widget.old?.kind ?? 'crops';
  late var _until =
      widget.old?.until ??
      DateTime(widget.today.year + 1, widget.today.month, widget.today.day);

  @override
  void initState() {
    super.initState();
    if (widget.old == null) _fill();
  }

  /// The name of the last policy of this kind, and for crops their area.
  void _fill() {
    final last = widget.before.where((p) => p.kind == _kind).toList()
      ..sort((a, b) => b.until.compareTo(a.until));
    _name.text = last.firstOrNull?.name ?? '';
    _area.text = _kind == 'crops' && widget.cropArea > 0
        ? formatHectares(widget.cropArea)
        : '';
  }

  @override
  void dispose() {
    _name.dispose();
    _area.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t('duty.policy.add')),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final kind in ['crops', 'oc', 'building'])
                ChoiceChip(
                  label: Text(t('duty.policy.$kind')),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() {
                    _kind = kind;
                    if (widget.old == null) _fill();
                  }),
                ),
            ],
          ),
          TextField(
            controller: _name,
            decoration: InputDecoration(labelText: t('duty.policy.name')),
          ),
          gap,
          DateField(
            label: t('duty.policy.date'),
            value: _until,
            clearable: false,
            onChanged: (d) => setState(() => _until = d!),
          ),
          if (_kind == 'crops')
            TextField(
              controller: _area,
              keyboardType: decimalKeyboard,
              inputFormatters: decimalInput,
              decoration: InputDecoration(labelText: t('duty.policy.area')),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(t('shape.cancel')),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, (
          id: widget.old?.id ?? Store.newId(),
          kind: _kind,
          name: _name.text.trim().isEmpty
              ? t('duty.policy.$_kind')
              : _name.text.trim(),
          until: _until,
          area: _kind == 'crops' ? parseHectares(_area.text) ?? 0 : 0,
        )),
        child: Text(t('action.save')),
      ),
    ],
  );
}

/// What an inspection asks for: the gaps in the records, the duties under the
/// nitrates programme, the photos and one file with everything.
class InspectionPage extends StatefulWidget {
  const InspectionPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<InspectionPage> createState() => _InspectionState();
}

class _InspectionState extends State<InspectionPage> {
  late var _year = widget.farm.today.year;

  Farm get farm => widget.farm;

  List<Treatment> get _sprays => [
    for (final x in farm.treatments)
      if (x.date.year == _year) x,
  ];

  /// Manure spread on parcels declared for a scheme: a photo or a declaration
  /// is due within 14 days.
  List<({String key, String parcels, DateTime by})> get _photos {
    final numbers = {for (final p in farm.allParcels) p.id: p.number};
    final out = <({String key, String parcels, DateTime by})>[];
    for (final f in farm.fertilisations) {
      if (f.date.year != _year) continue;
      final scheme = switch (f.type.name) {
        'naturalSolid' => 'manure12h',
        'naturalLiquid' => 'slurryApplied',
        _ => null,
      };
      if (scheme == null) continue;
      final wanted = [
        for (final d in farm.declarations)
          if (d.season == _year && d.schemes.any((s) => s.name == scheme))
            ?numbers[d.parcelId],
      ];
      if (!f.parcels.split(RegExp(r'[,;] *')).any(wanted.contains)) continue;
      final by = DateTime(f.date.year, f.date.month, f.date.day + 14);
      out.add((
        key: 'photo-${by.toIso8601String().substring(0, 10)}-${f.parcels}',
        parcels: f.parcels,
        by: by,
      ));
    }
    return out..sort((a, b) => a.by.compareTo(b.by));
  }

  Future<void> _folder() {
    final from = DateTime(_year), to = DateTime(_year, 12, 31);
    final sprays = _sprays.reversed.toList();
    final gaps = sprays.where((x) => x.incomplete).toList();
    final numbers = {for (final p in farm.allParcels) p.id: p.number};
    return savePdf(
      context,
      name: 'miedza-teczka-$_year',
      title: t('duty.folder.title', {'year': _year}),
      sections: [
        if (gaps.isNotEmpty)
          (
            title: t('duty.folder.gaps'),
            header: [t('print.works.column1'), t('print.works.column2'), ''],
            rows: [
              for (final x in gaps)
                [formatDate(x.date), x.cropName, missingText(x)],
            ],
          ),
        ...pdfSections(sprays, [
          for (final x in farm.otherUses)
            if (x.date.year == _year) x,
        ], (x) => parcelIds(farm, x)),
        ...fertiliserSections(farm, from, to),
        ...workSections(farm, from, to),
        ...animalSections(farm),
        (
          title: t('soil.title'),
          header: [
            t('print.works.column1'),
            t('duty.folder.parcel'),
            'pH',
            'P2O5',
            'K2O',
            'Mg',
          ],
          rows: [
            for (final s in farm.soilTests)
              [
                formatDate(s.date),
                numbers[s.parcelId] ?? '',
                s.ph,
                s.p2o5,
                s.k2o,
                s.mg,
              ],
          ],
        ),
        (
          title: t('cert.title'),
          header: [
            t('duty.folder.cert'),
            t('print.works.column1'),
            t('duty.folder.until'),
          ],
          rows: [
            for (final c in farm.certificates)
              [
                c.name.isEmpty ? t('due.${c.kind.name}', {'name': ''}) : c.name,
                formatDate(c.date),
                formatDate(c.due),
              ],
          ],
        ),
        (
          title: t('duty.folder.photos'),
          header: [
            t('print.works.column1'),
            t('duty.folder.parcel'),
            t('duty.folder.note'),
          ],
          rows: [
            for (final p in farm.photos)
              if (p.date.year == _year)
                [formatDate(p.date), numbers[p.parcelId] ?? '', p.note],
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final sprays = _sprays;
      final gaps = sprays.where((x) => x.incomplete).toList();
      final done = farm.doneDuties;
      final photos = _photos;
      return Scaffold(
        bottomNavigationBar: FormFooter(
          label: t('duty.folder.save'),
          icon: Icons.folder_zip_outlined,
          onPressed: _folder,
        ),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('duty.inspection')),
        ),
        body: PageBody(
          maxWidth: 1100,
          children: split(
            context,
            [
              Wrap(
                spacing: 8,
                children: [
                  for (final year in [farm.today.year - 1, farm.today.year])
                    ChoiceChip(
                      label: Text('$year'),
                      selected: _year == year,
                      onSelected: (_) => setState(() => _year = year),
                    ),
                ],
              ),
              gap,
              InfoCard(
                title: t('duty.sprays'),
                sub: t(gaps.isEmpty ? 'duty.sprays.full' : 'duty.sprays.gaps', {
                  'count': gaps.length,
                  'all': sprays.length,
                }),
                warn: gaps.isNotEmpty,
                trailing: gaps.isEmpty ? '✓' : '!',
              ),
              for (final x in gaps)
                InfoCard(
                  warn: true,
                  leading: const Icon(Icons.warning_amber),
                  title: '${formatDate(x.date)} · ${x.cropName}',
                  sub: missingText(x),
                  trailing: '›',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => TreatmentForm(farm: farm, treatment: x),
                    ),
                  ),
                ),
            ],
            [
              InfoCard(
                title: t('duty.nitrogen'),
                sub: [
                  t('duty.n.farm', {
                    'ha': _number(farm.farmland),
                    'djp': _number(farm.allUnits),
                  }),
                  for (final key in nitrogenDuties(
                    farm.farmland,
                    farm.allUnits,
                  ))
                    t(key),
                ].join('\n'),
              ),
              InfoCard(
                title: t('duty.photos'),
                sub: photos.isEmpty ? t('duty.photos.none') : null,
                warn: photos.any((p) => !done.contains(p.key)),
                trailing: photos.every((p) => done.contains(p.key)) ? '✓' : '!',
              ),
              for (final p in photos)
                CheckboxListTile(
                  title: Text(t('parcel.title', {'number': p.parcels})),
                  subtitle: Text(
                    t('duty.photos.by', {'date': formatDate(p.by)}),
                  ),
                  value: done.contains(p.key),
                  onChanged: (v) => farm.setDone(p.key, v!),
                ),
              Fold(
                title: t('explain.why'),
                children: [
                  Text(t('duty.folder.about')),
                  gap,
                  Text(t('duty.sprays.note')),
                  gap,
                  Text(t('duty.n.dates')),
                  gap,
                  Text(t('duty.photos.note')),
                  const LinkButton(
                    label: 'Mobilna ARiMR',
                    url: 'https://www.gov.pl/web/arimr/mobilna-arimr',
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
