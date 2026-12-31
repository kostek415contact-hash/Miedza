import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../domain/fields/models.dart';
import '../../domain/records/records_pdf.dart';
import '../../l10n/strings.dart';
import 'records_page.dart';
import '../common/widgets.dart';
import 'work_pages.dart';

typedef LogEntry = ({Crop crop, String parcels, FieldStep step});

/// Every operation on every crop, newest first. Null filters let all through.
List<LogEntry> fieldLog(
  Farm farm, {
  String? parcelId,
  String? cropName,
  DateTime? from,
  DateTime? to,
}) {
  final numbers = {for (final p in farm.allParcels) p.id: p.number};
  return [
    for (final crop in farm.crops)
      if ((cropName == null || crop.name == cropName) &&
          (parcelId == null || crop.parts.any((p) => p.parcelId == parcelId)))
        for (final step in cropSteps(farm, crop))
          if ((from == null || !step.date.isBefore(from)) &&
              (to == null || !step.date.isAfter(to)))
            (
              crop: crop,
              parcels: crop.parts
                  .map((p) => numbers[p.parcelId] ?? '?')
                  .join(', '),
              step: step,
            ),
  ]..sort((a, b) => b.step.date.compareTo(a.step.date));
}

/// The list as a table, oldest first, the way records are read.
PdfSection fieldLogSection(List<LogEntry> entries) => (
  title: t('log.title'),
  header: [for (var i = 1; i <= 6; i++) t('log.column$i')],
  rows: [
    for (final e in entries.reversed)
      [
        e.step.done
            ? formatDate(e.step.date)
            : t('work.planned', {'date': formatDate(e.step.date)}),
        e.parcels,
        e.crop.name,
        formatHectares(e.step.area),
        e.step.title,
        e.step.notes.join('\n'),
      ],
  ],
);

class FieldLog extends StatefulWidget {
  const FieldLog({super.key, required this.farm});

  final Farm farm;

  @override
  State<FieldLog> createState() => _FieldLogState();
}

class _FieldLogState extends State<FieldLog> {
  String? _parcel, _crop;
  DateTime? _from, _to;

  Widget _filter(
    String label,
    String? value,
    Map<String, String> options,
    ValueChanged<String?> onChanged,
  ) => DropdownButtonFormField<String?>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: t(label)),
    items: [
      DropdownMenuItem(child: Text(t('log.all'))),
      for (final e in options.entries)
        DropdownMenuItem(value: e.key, child: Text(e.value)),
    ],
    onChanged: (v) => setState(() => onChanged(v)),
  );

  @override
  Widget build(BuildContext context) {
    final farm = widget.farm;
    final entries = fieldLog(
      farm,
      parcelId: _parcel,
      cropName: _crop,
      from: _from,
      to: _to,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _filter('log.parcel', _parcel, {
          for (final p in farm.allParcels) p.id: p.number,
        }, (v) => _parcel = v),
        gap,
        _filter('log.crop', _crop, {
          for (final c in farm.crops) c.name: c.name,
        }, (v) => _crop = v),
        gap,
        DateField(
          label: t('export.from'),
          value: _from,
          onChanged: (d) => setState(() => _from = d),
        ),
        gap,
        DateField(
          label: t('export.to'),
          value: _to,
          onChanged: (d) => setState(() => _to = d),
        ),
        gap,
        if (entries.isEmpty)
          Text(t('work.empty'), textAlign: TextAlign.center)
        else
          OutlinedButton(
            onPressed: () => savePdf(
              context,
              name: 'miedza-prace',
              title: t('log.title'),
              sections: [fieldLogSection(entries)],
            ),
            child: Text(t('export.pdf')),
          ),
        Paged(
          items: entries,
          builder: (e) => Card(
            child: ListTile(
              title: Text('${formatDate(e.step.date)} · ${e.step.title}'),
              subtitle: Text(
                [
                  '${t('parcel.title', {'number': e.parcels})} · '
                      '${e.crop.name} · ${formatHectares(e.step.area)} ha',
                  if (!e.step.done)
                    t('work.planned', {'date': formatDate(e.step.date)}),
                  ...e.step.notes,
                ].join('\n'),
              ),
              trailing: Icon(e.step.done ? Icons.check : Icons.schedule),
              onTap: e.step.page == null
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(builder: (_) => e.step.page!),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
