import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/core/store.dart';
import '../../domain/records/export.dart';
import '../../domain/fields/models.dart';
import '../../domain/records/other_use.dart';
import '../../domain/records/records_pdf.dart';
import '../../domain/records/treatment.dart';
import '../../l10n/strings.dart';
import 'fertilisation_list.dart';
import 'field_log.dart';
import 'other_use_form.dart';
import '../common/stage.dart';
import 'treatment_form.dart';
import '../common/widgets.dart';

void _open(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

/// Sprays and fertilisation.
class RecordsPage extends StatefulWidget {
  const RecordsPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage> {
  /// 0 sprays, 1 fertilisation, 2 all field works.
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final farm = widget.farm;
    final treatments = farm.treatments;
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t(['records.title', 'fert.title', 'log.title'][_tab])),
      ),
      body: PageBody(
        children: [
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: 0, label: Text(t('records.sprays'))),
              ButtonSegment(value: 1, label: Text(t('records.fert'))),
              ButtonSegment(value: 2, label: Text(t('records.works'))),
            ],
            selected: {_tab},
            onSelectionChanged: (v) => setState(() => _tab = v.single),
          ),
          gap,
          if (_tab == 2)
            FieldLog(farm: farm)
          else if (_tab == 1)
            ...fertilisationList(context, farm)
          else ...[
            if (farm.can('treatment'))
              FilledButton(
                onPressed: () => _open(context, TreatmentForm(farm: farm)),
                child: Text(t('treatment.add')),
              ),
            gap,
            if (farm.can('other_use'))
              OutlinedButton(
                onPressed: () => _open(context, OtherUseForm(farm: farm)),
                child: Text(t('use.add')),
              ),
            gap,
            if (treatments.isEmpty && farm.otherUses.isEmpty)
              Text(t('records.empty'), textAlign: TextAlign.center)
            else ...[
              OutlinedButton(
                onPressed: () => _open(context, ExportPage(farm: farm)),
                child: Text(t('export.title')),
              ),
              gap,
            ],
            Paged(
              items: treatments,
              builder: (x) => _TreatmentCard(farm: farm, x: x),
            ),
            Paged(
              items: farm.otherUses,
              builder: (x) => _OtherUseCard(farm: farm, x: x),
            ),
          ],
        ],
      ),
    );
  }
}

class _TreatmentCard extends StatelessWidget {
  const _TreatmentCard({required this.farm, required this.x});

  final Farm farm;
  final Treatment x;

  @override
  Widget build(BuildContext context) {
    final from = x.harvestFrom;
    return Card(
      child: ListTile(
        title: Text('${formatDate(x.date)} · ${x.cropName}'),
        subtitle: Text(
          [
            '${t('parcel.title', {'number': x.parcels})} · ${formatHectares(x.area)} ha',
            for (final p in x.products) '${p.name} · ${p.dose} ${p.unit}',
            if (from != null && from.isAfter(farm.today))
              t('treatment.harvest_from', {'date': formatDate(from)}),
            if (x.incomplete) missingText(x),
          ].join('\n'),
        ),
        trailing: x.incomplete ? const Icon(Icons.warning_amber) : null,
        onTap: () => _open(context, TreatmentForm(farm: farm, treatment: x)),
      ),
    );
  }
}

class _OtherUseCard extends StatelessWidget {
  const _OtherUseCard({required this.farm, required this.x});

  final Farm farm;
  final OtherUse x;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      title: Text('${formatDate(x.date)} · ${t('use.kind.${x.kind.name}')}'),
      subtitle: Text(
        [
          '${x.name} · ${x.quantity} ${x.quantityUnit}',
          [
            x.crop,
            x.place,
            '${x.size} ${sizeUnitName(x.sizeUnit)}',
          ].where((s) => s.isNotEmpty).join(' · '),
        ].join('\n'),
      ),
      trailing: x.incomplete ? const Icon(Icons.warning_amber) : null,
      onTap: () => _open(context, OtherUseForm(farm: farm, use: x)),
    ),
  );
}

class ExportPage extends StatefulWidget {
  const ExportPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  late DateTime _from = DateTime(widget.farm.today.year);
  late DateTime _to = widget.farm.today;

  /// Which register goes to the paper.
  var _what = 'sprays';

  /// 'year', 'before' or 'range'.
  var _period_ = 'year';

  void _choosePeriod(String value) => setState(() {
    _period_ = value;
    final year = widget.farm.today.year;
    if (value == 'year') {
      _from = DateTime(year);
      _to = widget.farm.today;
    } else if (value == 'before') {
      _from = DateTime(year - 1);
      _to = DateTime(year - 1, 12, 31);
    }
  });

  String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  String get _period => '${_day(_from)}-${_day(_to)}';

  Future<void> _saveCsv(String name, String csv) =>
      saveToFile(context, '$name-$_period.csv', utf8.encode(csv));

  Future<void> _savePdf(List<PdfSection> sections) => savePdf(
    context,
    name: 'miedza-${_what == 'sprays' ? 'ewidencja' : _what}-$_period',
    title: t('print.$_what.title', {
      'from': formatDate(_from),
      'to': formatDate(_to),
    }),
    sections: sections,
  );

  @override
  Widget build(BuildContext context) {
    final farm = widget.farm;
    final chosen = inRange(farm.treatments, _from, _to);
    final others = [
      for (final x in farm.otherUses.reversed)
        if (!x.date.isBefore(_from) && !x.date.isAfter(_to)) x,
    ];
    final incomplete =
        chosen.where((x) => x.incomplete).length +
        others.where((x) => x.incomplete).length;
    final sections = switch (_what) {
      'sprays' =>
        chosen.isEmpty && others.isEmpty
            ? const <PdfSection>[]
            : pdfSections(chosen, others, (x) => parcelIds(farm, x)),
      'fert' => fertiliserSections(farm, _from, _to),
      'animals' => animalSections(farm),
      _ => workSections(farm, _from, _to),
    };
    final count = _what == 'sprays'
        ? chosen.length + others.length
        : sections.fold(0, (sum, s) => sum + s.rows.length);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('export.title')),
      ),
      body: PageBody(
        children: [
          for (final (key, icon) in [
            ('sprays', Icons.water_drop_outlined),
            ('fert', Icons.grain),
            ('animals', Icons.pets),
            ('works', Icons.agriculture),
          ])
            Card(
              child: ListTile(
                leading: Icon(icon),
                title: Text(t('print.$key')),
                subtitle: Text(t('print.$key.what')),
                selected: _what == key,
                trailing: _what == key ? const Icon(Icons.check) : null,
                onTap: () => setState(() => _what = key),
              ),
            ),
          gap,
          if (_what != 'animals') ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final key in ['year', 'before', 'range'])
                  ChoiceChip(
                    label: Text(t('print.period.$key')),
                    selected: _period_ == key,
                    onSelected: (_) => _choosePeriod(key),
                  ),
              ],
            ),
            gap,
          ],
          if (_what != 'animals' && _period_ == 'range') ...[
            DateField(
              label: t('export.from'),
              value: _from,
              clearable: false,
              onChanged: (d) => setState(() => _from = d!),
            ),
            gap,
            DateField(
              label: t('export.to'),
              value: _to,
              clearable: false,
              onChanged: (d) => setState(() => _to = d!),
            ),
            gap,
          ],
          Text(t('export.count', {'count': count})),
          if (_what == 'sprays') ...[
            Text(
              t('export.note2027'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (incomplete > 0)
              Text(t('export.incomplete', {'count': incomplete})),
            gap,
            OutlinedButton(
              onPressed: chosen.isEmpty
                  ? null
                  : () => _saveCsv(
                      'miedza-opryski',
                      treatmentsCsv(chosen, [
                        for (var i = 1; i <= 17; i++) t('export.column$i'),
                      ], (x) => parcelIds(farm, x)),
                    ),
              child: Text(t('export.save')),
            ),
            if (others.isNotEmpty) ...[
              gap,
              OutlinedButton(
                onPressed: () => _saveCsv(
                  'miedza-nasiona-pomieszczenia',
                  otherUsesCsv(
                    others,
                    [for (var i = 1; i <= 16; i++) t('use.column$i')],
                    (k) => t('use.kind.${k.name}'),
                    sizeUnitName,
                  ),
                ),
                child: Text(t('export.other')),
              ),
            ],
          ],
        ],
      ),
      bottomNavigationBar: FormFooter(
        label: count == 0 ? null : t('export.pdf'),
        onPressed: () => _savePdf(sections),
        back: Navigator.canPop(context),
      ),
    );
  }
}

/// The fertilisation done between two days, oldest first.
List<PdfSection> fertiliserSections(Farm farm, DateTime from, DateTime to) {
  final crops = {for (final c in farm.crops) c.id: c};
  final chosen = [
    for (final f in farm.fertilisations)
      if (!f.date.isBefore(from) && !f.date.isAfter(to)) f,
  ]..sort((a, b) => a.date.compareTo(b.date));
  return [
    if (chosen.isNotEmpty)
      (
        title: t('print.fert'),
        header: [for (var i = 1; i <= 4; i++) t('print.fert.column$i')],
        rows: [
          for (final f in chosen)
            [
              formatDate(f.date),
              crops[f.cropId]?.name ?? '',
              f.name,
              '${f.dose} ${f.type.unit}',
            ],
        ],
      ),
  ];
}

/// The animals on the farm today.
List<PdfSection> animalSections(Farm farm) {
  final here = [
    for (final a in farm.animals)
      if (a.goneEvent.isEmpty) a,
  ]..sort((a, b) => a.tag.compareTo(b.tag));
  return [
    if (here.isNotEmpty)
      (
        title: t('print.animals'),
        header: [for (var i = 1; i <= 6; i++) t('print.animals.column$i')],
        rows: [
          for (final a in here)
            [
              a.tag,
              a.name,
              t('herd.kind.${a.kind.name}'),
              if (a.born case final born?) formatDate(born) else '',
              a.building,
              '${a.count}',
            ],
        ],
      ),
  ];
}

/// Every field work between two days, oldest first.
List<PdfSection> workSections(Farm farm, DateTime from, DateTime to) {
  final entries = fieldLog(farm, from: from, to: to).reversed.toList();
  return [
    if (entries.isNotEmpty)
      (
        title: t('print.works'),
        header: [for (var i = 1; i <= 5; i++) t('print.works.column$i')],
        rows: [
          for (final e in entries)
            [
              formatDate(e.step.date),
              e.crop.name,
              e.parcels,
              formatHectares(e.step.area),
              [e.step.title, ...e.step.notes].join('\n'),
            ],
        ],
      ),
  ];
}

/// The three tables of the annex to regulation 2023/564.
List<PdfSection> pdfSections(
  List<Treatment> fields,
  List<OtherUse> others, [
  String Function(Treatment)? location,
]) {
  String date(DateTime d, String time) =>
      [formatDate(d), if (time.isNotEmpty) time].join(' ');
  String lines(Iterable<String> parts) =>
      parts.where((s) => s.isNotEmpty).join('\n');
  List<String> heads(String prefix, int count) => [
    for (var i = 1; i <= count; i++) t('$prefix$i'),
  ];
  List<String> other(OtherUse u) => [
    date(u.date, u.time),
    lines([u.name, u.permitNo]),
    '${u.quantity} ${u.quantityUnit}',
    u.place,
    '${u.size} ${sizeUnitName(u.sizeUnit)}',
    if (u.rate case final r?)
      '${formatRate(r)} ${u.quantityUnit}/${sizeUnitName(u.sizeUnit)}'
    else
      '',
    lines([u.crop, u.eppo, if (u.bbch.isNotEmpty) 'BBCH ${u.bbch}']),
    lines([u.method, u.reason]),
  ];
  return [
    (
      title: t('pdf.fields'),
      header: heads('pdf.field', 8),
      rows: [
        for (final x in fields)
          for (final p in x.products)
            [
              date(x.date, x.time),
              lines([p.name, p.permitNo]),
              '${p.dose} ${p.unit}',
              lines([x.parcels, x.plotLabel, location?.call(x) ?? '']),
              formatHectares(x.area),
              lines([x.cropName, x.eppo]),
              x.bbch,
              x.reason,
            ],
      ],
    ),
    (
      title: t('pdf.enclosed'),
      header: heads('pdf.room', 8),
      rows: [
        for (final u in others)
          if (u.kind == UseKind.enclosed) other(u),
      ],
    ),
    (
      title: t('pdf.seed'),
      header: heads('pdf.material', 8),
      rows: [
        for (final u in others)
          if (u.kind == UseKind.seed) other(u),
      ],
    ),
  ];
}

void _say(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Builds the tables with fonts holding Polish letters and saves the file.
Future<void> savePdf(
  BuildContext context, {
  required String name,
  required String title,
  required List<PdfSection> sections,
}) async {
  final font = await rootBundle.load('assets/fonts/DejaVuSans.ttf');
  final bold = await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf');
  final bytes = await recordsPdf(
    title: title,
    footer: (page, pages) =>
        '${t('pdf.disclaimer')}   ${t('pdf.page', {'page': page, 'pages': pages})}',
    sections: sections,
    font: font,
    boldFont: bold,
  );
  if (context.mounted) await saveToFile(context, '$name.pdf', bytes);
}

/// Lets the user choose where to keep a file.
Future<void> saveToFile(
  BuildContext context,
  String name,
  Uint8List bytes,
) async {
  try {
    final saved = await FilePicker.saveFile(fileName: name, bytes: bytes);
    if (saved != null && context.mounted) _say(context, t('file.saved'));
  } catch (e) {
    if (context.mounted) _say(context, t('file.error', {'error': e}));
  }
}

Future<void> makeBackup(BuildContext context, Farm farm) => saveToFile(
  context,
  'miedza-kopia-${farm.today.toIso8601String().substring(0, 10)}.db',
  Uint8List.fromList(farm.store.snapshot()),
);

/// Restores a backup into nowhere, to see that it works: the chosen file, or
/// without [fromFile] one made now.
Future<void> checkBackup(
  BuildContext context,
  Farm farm, {
  required bool fromFile,
}) async {
  Directory? dir;
  try {
    final picked = fromFile ? await FilePicker.pickFile() : null;
    if (fromFile && picked == null) return;
    dir = Directory.systemTemp.createTempSync('miedza');
    final copy = File('${dir.path}/check.db')
      ..writeAsBytesSync(
        picked == null ? farm.store.snapshot() : await picked.readAsBytes(),
      );
    final count = Store.tryBackup(copy.path);
    farm.store.setLocal(
      'backup_checked',
      farm.today.toIso8601String().substring(0, 10),
    );
    farm.reload();
    if (context.mounted) {
      _say(context, t('backup.works', {'count': count}));
    }
  } on FormatException {
    if (context.mounted) _say(context, t('backup.not_backup'));
  } catch (e) {
    if (context.mounted) _say(context, t('file.error', {'error': e}));
  } finally {
    dir?.deleteSync(recursive: true);
  }
}

Future<void> restoreBackup(BuildContext context, Farm farm) async {
  Directory? dir;
  try {
    final picked = await FilePicker.pickFile();
    if (picked == null || !context.mounted) return;
    final yes = await confirm(
      context,
      t('backup.restore'),
      t('backup.confirm'),
      t('backup.restore'),
    );
    if (!yes || !context.mounted) return;
    // a copy, because Android hands out an address instead of a path
    dir = Directory.systemTemp.createTempSync('miedza');
    final copy = File('${dir.path}/restore.db')
      ..writeAsBytesSync(await picked.readAsBytes());
    farm.restore(copy.path);
    if (context.mounted) _say(context, t('backup.restored'));
  } on FormatException {
    if (context.mounted) _say(context, t('backup.not_backup'));
  } catch (e) {
    if (context.mounted) _say(context, t('file.error', {'error': e}));
  } finally {
    dir?.deleteSync(recursive: true);
  }
}

/// "Missing: EPPO code, growth stage" for a spray.
String missingText(Treatment x) => t('duty.missing', {
  'list': x.missing.map((m) => t('duty.field.$m')).join(', '),
});

/// The identifiers of the parcels a spray was done on: where it was.
String parcelIds(Farm farm, Treatment x) {
  final crop = farm.crops.where((c) => c.id == x.cropId).firstOrNull;
  return [
    for (final p in farm.allParcels)
      if (p.cadastralId.isNotEmpty && (crop?.areaOn(p.id) ?? 0) > 0)
        p.cadastralId,
  ].join(', ');
}
