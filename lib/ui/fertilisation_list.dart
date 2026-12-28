import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../domain/field_work.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import 'fertilisation_form.dart';
import 'records_page.dart';
import 'widgets.dart';

/// The record of nitrogen fertilisation.
List<Widget> fertilisationList(BuildContext context, Farm farm) {
  final all = farm.fertilisations;
  final land = farm.parcels.fold(0, (sum, p) => sum + p.area);
  final natural = naturalNitrogenPerHa(all, farm.today.year, land);
  void open(Fertilisation? entry) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => FertilisationForm(farm: farm, entry: entry),
    ),
  );
  return [
    Card(
      child: ListTile(
        leading: Icon(natural > 170 ? Icons.warning_amber : Icons.info_outline),
        title: Text(
          t('fert.natural', {
            'year': farm.today.year,
            'kg': formatAmount(natural),
          }),
        ),
        subtitle: Text(
          t(land >= 1000 ? 'fert.required' : 'fert.required_animals'),
        ),
      ),
    ),
    gap,
    FilledButton(onPressed: () => open(null), child: Text(t('fert.add'))),
    gap,
    if (all.isEmpty)
      Text(t('fert.empty'), textAlign: TextAlign.center)
    else ...[
      OutlinedButton(
        onPressed: () => saveToFile(
          context,
          'miedza-nawozenie.csv',
          Uint8List.fromList(
            utf8.encode(
              fertilisationsCsv(all, [
                for (var i = 1; i <= 13; i++) t('fert.column$i'),
              ], (x) => t('fert.type.${x.name}')),
            ),
          ),
        ),
        child: Text(t('export.save')),
      ),
      gap,
    ],
    for (final f in all)
      Card(
        child: ListTile(
          title: Text('${formatDate(f.date)} · ${f.cropName}'),
          subtitle: Text(
            [
              '${t('parcel.title', {'number': f.parcels})} · ${formatHectares(f.area)} ha',
              '${f.name} · ${f.dose} ${f.type.unit}',
              t('fert.result', {
                'perHa': formatAmount(f.nitrogenPerHa),
                'total': formatAmount(f.nitrogenTotal),
              }),
            ].join('\n'),
          ),
          onTap: () => open(f),
        ),
      ),
  ];
}
