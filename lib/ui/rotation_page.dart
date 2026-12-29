import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/register_asset.dart';
import '../data/store.dart';
import '../domain/crop_catalog.dart';
import '../domain/models.dart';
import '../domain/geo.dart';
import '../domain/rotation.dart';
import '../domain/rotation_extras.dart';
import '../domain/soil.dart';
import '../l10n/strings.dart';
import 'fields_page.dart' show SeasonPicker;
import 'records_page.dart' show savePdf;
import 'widgets.dart';

part 'rotation_plan_page.dart';

/// The catalogue key of a crop name; the name itself when it is not there.
String cropKey(String name) =>
    cropCatalog.keys.where((k) => t(k) == name).firstOrNull ?? name;

/// Crops to propose: those chosen, by default those the farm has grown.
Set<String> _wantedOn(Farm farm) => farm.rotationCrops.isNotEmpty
    ? farm.rotationCrops
    : {
        for (final c in farm.crops)
          if (c.kind == CropKind.main &&
              cropCatalog.containsKey(cropKey(c.name)))
            cropKey(c.name),
      };

Map<CropGroup, int> _breaksOn(Farm farm) => {
  for (final e in defaultBreaks.entries)
    e.key: farm.rotationBreaks[e.key.name] ?? e.value,
};

/// The key of the largest main crop of a parcel in every season.
Map<int, String> _historyOf(Farm farm, String parcel) {
  final mine = [
    for (final c in farm.crops)
      if (c.kind == CropKind.main && c.areaOn(parcel) > 0) c,
  ]..sort((a, b) => a.areaOn(parcel).compareTo(b.areaOn(parcel)));
  return {for (final c in mine) c.season: cropKey(c.name)};
}

SoilCategory? _soilOf(Farm farm, String parcel) =>
    farm.soilTests.where((x) => x.parcelId == parcel).firstOrNull?.category;

/// Past crops of every parcel and what could follow them.
class RotationPage extends StatelessWidget {
  const RotationPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: Text(t('rotation.title'))),
      body: PageBody(children: _content(context)),
    ),
  );

  List<Widget> _content(BuildContext context) {
    final season = farm.season;
    final crops = farm.crops;
    final theme = Theme.of(context);
    final report = gaec7(season, crops, cropKey);
    final wanted = _wantedOn(farm);
    String percent(double v) => '${(v * 100).floor()}%';
    String nameOf(String key) => cropCatalog.containsKey(key) ? t(key) : key;
    return [
      SeasonPicker(farm: farm),
      Card(
        color: report.met ? null : theme.colorScheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('GAEC 7', style: theme.textTheme.titleMedium),
              if (report.arable == 0)
                Text(t('rotation.no_crops', {'season': season}))
              else ...[
                Text(
                  t(
                    !report.applies
                        ? 'rotation.not_applying'
                        : report.met
                        ? 'rotation.met'
                        : 'rotation.not_met',
                    {'area': formatHectares(report.arable)},
                  ),
                ),
                Text(
                  '${t(report.rotation ? 'rotation.yes' : 'rotation.no')} '
                  '${t('rotation.rotated', {'share': percent(report.changed)})}',
                ),
                if (report.fourth.isNotEmpty)
                  Text(
                    t('rotation.fourth', {
                      'numbers': farm.parcels
                          .where((p) => report.fourth.contains(p.id))
                          .map((p) => p.number)
                          .join(', '),
                    }),
                  ),
                Text(
                  '${t(report.diversification ? 'rotation.yes' : 'rotation.no')} '
                  '${t('rotation.diversified', {'count': report.shares.length, 'share': percent(report.shares.first)})}',
                ),
              ],
              Text(t('rotation.law'), style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
      gap,
      Card(
        child: ExpansionTile(
          shape: const Border(),
          title: Text(t('rotation.wanted', {'count': wanted.length})),
          childrenPadding: const EdgeInsets.all(12),
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final key in cropCatalog.keys)
                  if (groupOf(key) != CropGroup.fruit)
                    FilterChip(
                      label: Text(t(key)),
                      selected: wanted.contains(key),
                      onSelected: (on) => farm.setRotationCrops({
                        ...wanted.where((k) => k != key),
                        if (on) key,
                      }),
                    ),
              ],
            ),
          ],
        ),
      ),
      FilledButton.icon(
        icon: const Icon(Icons.auto_awesome),
        label: Text(t('rotation.auto')),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => RotationPlanPage(farm: farm)),
        ),
      ),
      gap,
      if (farm.parcels.isEmpty) Text(t('rotation.no_parcels')),
      for (final parcel in farm.parcels)
        _parcel(context, parcel, wanted, nameOf),
      Text(t('rotation.advice_note'), style: theme.textTheme.bodySmall),
    ];
  }

  Widget _parcel(
    BuildContext context,
    Parcel parcel,
    Set<String> wanted,
    String Function(String) nameOf,
  ) {
    final season = farm.season;
    final mine = [
      for (final c in farm.crops)
        if (c.kind == CropKind.main && c.areaOn(parcel.id) > 0) c,
    ];
    final history = _historyOf(farm, parcel.id);
    final current = [
      for (final c in mine)
        if (c.season == season) c.name,
    ];
    final soil = _soilOf(farm, parcel.id);
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${parcel.number} · ${formatHectares(parcel.area)} ha',
              style: theme.textTheme.titleMedium,
            ),
            for (var year = season - 3; year < season; year++)
              Text(
                '$year: ${history[year] == null ? '—' : nameOf(history[year]!)}',
              ),
            if (current.isNotEmpty)
              Text(
                '$season: ${current.join(', ')}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              )
            else
              for (final p in proposals(
                season: season,
                history: history,
                wanted: wanted,
                soil: soil,
                breaks: _breaksOn(farm),
              ).take(3))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t(p.key)),
                  subtitle: p.advice.isEmpty
                      ? null
                      : Text(
                          p.advice
                              .map((a) => t('rotation.advice.${a.name}'))
                              .join(' · '),
                        ),
                  trailing: TextButton(
                    onPressed: () => _add(context, parcel, p.key),
                    child: Text(t('rotation.add')),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _add(BuildContext context, Parcel parcel, String key) async {
    final yes = await confirm(
      context,
      t('rotation.add'),
      t('rotation.add.question', {
        'crop': t(key),
        'number': parcel.number,
        'season': farm.season,
      }),
      t('rotation.add'),
    );
    if (!yes) return;
    farm.saveCrop(
      Crop(
        id: Store.newId(),
        name: t(key),
        season: farm.season,
        eppo: cropCatalog[key]!,
        parts: [CropPart(parcel.id, parcel.area)],
      ),
    );
  }
}
