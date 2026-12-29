import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../domain/export.dart';
import '../domain/models.dart';
import '../domain/other_use.dart';
import '../domain/records_pdf.dart';
import '../domain/treatment.dart';
import '../l10n/strings.dart';
import 'fertilisation_list.dart';
import 'field_log.dart';
import 'other_use_form.dart';
import 'treatment_form.dart';
import 'widgets.dart';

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
      appBar: AppBar(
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
            for (final x in treatments) _TreatmentCard(farm: farm, x: x),
            for (final x in farm.otherUses) _OtherUseCard(farm: farm, x: x),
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
            if (x.incomplete) t('treatment.incomplete'),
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

  String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  String get _period => '${_day(_from)}-${_day(_to)}';

  Future<void> _saveCsv(String name, String csv) =>
      saveToFile(context, '$name-$_period.csv', utf8.encode(csv));

  Future<void> _savePdf(List<Treatment> chosen, List<OtherUse> others) =>
      savePdf(
        context,
        name: 'miedza-ewidencja-$_period',
        title: t('pdf.title', {
          'from': formatDate(_from),
          'to': formatDate(_to),
        }),
        sections: pdfSections(chosen, others),
      );

  @override
  Widget build(BuildContext context) {
    final chosen = inRange(widget.farm.treatments, _from, _to);
    final others = [
      for (final x in widget.farm.otherUses.reversed)
        if (!x.date.isBefore(_from) && !x.date.isAfter(_to)) x,
    ];
    final incomplete =
        chosen.where((x) => x.incomplete).length +
        others.where((x) => x.incomplete).length;
    return Scaffold(
      appBar: AppBar(title: Text(t('export.title'))),
      body: PageBody(
        children: [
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
          Text(t('export.count', {'count': chosen.length + others.length})),
          Text(
            t('export.note2027'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (incomplete > 0)
            Text(t('export.incomplete', {'count': incomplete})),
          gap,
          FilledButton(
            onPressed: chosen.isEmpty && others.isEmpty
                ? null
                : () => _savePdf(chosen, others),
            child: Text(t('export.pdf')),
          ),
          gap,
          OutlinedButton(
            onPressed: chosen.isEmpty
                ? null
                : () => _saveCsv(
                    'miedza-opryski',
                    treatmentsCsv(chosen, [
                      for (var i = 1; i <= 16; i++) t('export.column$i'),
                    ]),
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
      ),
    );
  }
}

/// The three tables of the annex to regulation 2023/564.
List<PdfSection> pdfSections(List<Treatment> fields, List<OtherUse> others) {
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
              lines([x.parcels, x.plotLabel]),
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
    footer: (page, pages) => t('pdf.page', {'page': page, 'pages': pages}),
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
