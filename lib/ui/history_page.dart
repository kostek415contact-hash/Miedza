import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import 'crop_form.dart';
import 'fields_page.dart';
import 'widgets.dart';
import 'stage.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) {
    final numbers = {for (final p in farm.allParcels) p.id: p.number};
    final ended =
        farm.crops.where((c) => c.season == farm.season && c.ended).toList()
          ..sort((a, b) => b.endedOn!.compareTo(a.endedOn!));
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('history.title')),
      ),
      body: PageBody(
        children: [
          SeasonPicker(farm: farm),
          if (ended.isEmpty)
            Text(t('history.empty'), textAlign: TextAlign.center),
          for (final c in ended)
            Card(
              child: ListTile(
                title: Text('${c.name} · ${formatHectares(c.area)} ha'),
                subtitle: Text(
                  [
                    c.parts
                        .map(
                          (p) => t('parcel.title', {
                            'number': numbers[p.parcelId] ?? '?',
                          }),
                        )
                        .join(', '),
                    '${t('end.${c.endKind!.name}')} ${formatDate(c.endedOn!)}',
                    if (c.yieldPerHa.isNotEmpty)
                      t('history.yield', {'value': c.yieldPerHa}),
                  ].join('\n'),
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => CropForm(farm: farm, crop: c),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
