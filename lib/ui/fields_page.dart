import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../domain/models.dart';
import '../domain/treatment.dart';
import '../l10n/strings.dart';
import 'crop_form.dart';
import 'deadline_pages.dart';
import 'map_page.dart';
import 'parcel_form.dart';
import 'widgets.dart';

void _open(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

class SeasonPicker extends StatelessWidget {
  const SeasonPicker({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      IconButton(
        tooltip: t('season.previous'),
        icon: const Icon(Icons.chevron_left),
        onPressed: () => farm.setSeason(farm.season - 1),
      ),
      Text(
        t('season', {'year': farm.season}),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      IconButton(
        tooltip: t('season.next'),
        icon: const Icon(Icons.chevron_right),
        onPressed: () => farm.setSeason(farm.season + 1),
      ),
    ],
  );
}

class FieldsPage extends StatelessWidget {
  const FieldsPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) {
    final parcels = farm.parcels;
    final crops = farm.crops;
    final active = crops
        .where((c) => c.season == farm.season && !c.ended)
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(t('fields.title'))),
      body: PageBody(
        children: [
          SeasonPicker(farm: farm),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _open(context, MapPage(farm: farm)),
                  icon: const Icon(Icons.map_outlined),
                  label: Text(t('map.title')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _open(context, DeadlinesPage(farm: farm)),
                  icon: const Icon(Icons.event),
                  label: Text(
                    soon(farm) == 0
                        ? t('due.title')
                        : '${t('due.title')} (${soon(farm)})',
                  ),
                ),
              ),
            ],
          ),
          gap,
          if (parcels.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text(t('fields.empty'), textAlign: TextAlign.center),
            )
          else ...[
            Text(
              t('fields.summary', {
                'parcels': parcels.length,
                'crops': active.length,
                'area': formatHectares(
                  parcels.fold(0, (sum, p) => sum + p.area),
                ),
              }),
              textAlign: TextAlign.center,
            ),
            gap,
          ],
          for (final parcel in parcels)
            _ParcelCard(farm: farm, parcel: parcel, all: crops, active: active),
          if (parcels.isNotEmpty) ...[
            FilledButton(
              onPressed: () => _open(context, CropForm(farm: farm)),
              child: Text(t('crop.add')),
            ),
            gap,
          ],
          OutlinedButton(
            onPressed: () => _open(context, ParcelForm(farm: farm)),
            child: Text(t('parcel.add')),
          ),
        ],
      ),
    );
  }
}

class _ParcelCard extends StatelessWidget {
  const _ParcelCard({
    required this.farm,
    required this.parcel,
    required this.all,
    required this.active,
  });

  final Farm farm;
  final Parcel parcel;
  final List<Crop> all;
  final List<Crop> active;

  Widget? _cropNotes(Crop crop) {
    final from = harvestAllowedFrom(farm.treatmentsOf(crop.id));
    final notes = [
      if (crop.kind != CropKind.main) t('crop.kind.${crop.kind.name}'),
      if (from != null && from.isAfter(farm.today))
        t('treatment.harvest_from', {'date': formatDate(from)}),
    ];
    return notes.isEmpty ? null : Text(notes.join('\n'));
  }

  @override
  Widget build(BuildContext context) {
    final here = active.where((c) => c.areaOn(parcel.id) > 0).toList();
    final used = peakUsage(
      parcel.id,
      all.where((c) => c.season == farm.season),
    );
    final subtitle = [
      parcel.name,
      parcel.precinct,
      parcel.commune,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            title: Text(
              t('parcel.title', {'number': parcel.number}),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: subtitle.isEmpty ? null : Text(subtitle),
            trailing: Text('${formatHectares(parcel.area)} ha'),
            onTap: () => _open(context, ParcelForm(farm: farm, parcel: parcel)),
          ),
          if (used > parcel.area)
            ListTile(
              leading: const Icon(Icons.warning_amber),
              title: Text(
                t('parcel.over', {
                  'used': formatHectares(used),
                  'area': formatHectares(parcel.area),
                }),
              ),
            ),
          const Divider(height: 1),
          for (final crop in here)
            ListTile(
              title: Text(
                [
                  crop.plotLabel,
                  crop.name,
                ].where((s) => s.isNotEmpty).join(' · '),
              ),
              subtitle: _cropNotes(crop),
              trailing: Text('${formatHectares(crop.areaOn(parcel.id))} ha ›'),
              onTap: () => _open(context, CropForm(farm: farm, crop: crop)),
            ),
          if (here.isEmpty) ListTile(title: Text(t('fields.no_crops'))),
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurface,
            ),
            onPressed: () =>
                _open(context, CropForm(farm: farm, parcelId: parcel.id)),
            icon: const Icon(Icons.add),
            label: Text(t('crop.add')),
          ),
        ],
      ),
    );
  }
}
