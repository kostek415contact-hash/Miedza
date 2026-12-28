import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../domain/export.dart';
import '../domain/models.dart';
import '../domain/treatment.dart';
import '../l10n/strings.dart';
import 'fertilisation_list.dart';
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
  bool _fertilisation = false;

  @override
  Widget build(BuildContext context) {
    final farm = widget.farm;
    final treatments = farm.treatments;
    return Scaffold(
      appBar: AppBar(
        title: Text(t(_fertilisation ? 'fert.title' : 'records.title')),
      ),
      body: PageBody(
        children: [
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(t('records.sprays'))),
              ButtonSegment(value: true, label: Text(t('records.fert'))),
            ],
            selected: {_fertilisation},
            onSelectionChanged: (v) =>
                setState(() => _fertilisation = v.single),
          ),
          gap,
          if (_fertilisation)
            ...fertilisationList(context, farm)
          else ...[
            FilledButton(
              onPressed: () => _open(context, TreatmentForm(farm: farm)),
              child: Text(t('treatment.add')),
            ),
            gap,
            if (treatments.isEmpty)
              Text(t('records.empty'), textAlign: TextAlign.center)
            else ...[
              OutlinedButton(
                onPressed: () => _open(context, ExportPage(farm: farm)),
                child: Text(t('export.title')),
              ),
              gap,
            ],
            for (final x in treatments) _TreatmentCard(farm: farm, x: x),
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

class ExportPage extends StatefulWidget {
  const ExportPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  late DateTime _from = DateTime(widget.farm.today.year);
  late DateTime _to = widget.farm.today;

  Future<void> _export(List<Treatment> chosen) async {
    final header = [for (var i = 1; i <= 16; i++) t('export.column$i')];
    final csv = treatmentsCsv(chosen, header);
    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    await saveToFile(
      context,
      'miedza-opryski-${day(_from)}-${day(_to)}.csv',
      Uint8List.fromList(utf8.encode(csv)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chosen = inRange(widget.farm.treatments, _from, _to);
    final incomplete = chosen.where((x) => x.incomplete).length;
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
          Text(t('export.count', {'count': chosen.length})),
          if (incomplete > 0)
            Text(t('export.incomplete', {'count': incomplete})),
          gap,
          FilledButton(
            onPressed: chosen.isEmpty ? null : () => _export(chosen),
            child: Text(t('export.save')),
          ),
        ],
      ),
    );
  }
}

void _say(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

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
