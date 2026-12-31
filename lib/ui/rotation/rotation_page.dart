import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../data/core/duties.dart';
import '../../data/core/farm.dart';
import '../../data/maps/parcel_split.dart';
import '../../data/registers/register_asset.dart';
import '../../data/core/store.dart';
import '../../domain/fields/crop_catalog.dart';
import '../../domain/records/field_work.dart' show formatAmount;
import '../../domain/fields/geo.dart';
import '../../domain/rotation/organise.dart';
import '../../domain/fields/models.dart';
import '../../domain/rotation/rotation.dart';
import '../../domain/rotation/rotation_extras.dart';
import '../../domain/fields/soil.dart';
import '../../l10n/strings.dart';
import '../fields/fields_page.dart' show SeasonPicker;
import '../fields/soil_pages.dart';
import '../common/widgets.dart';
import '../../domain/fields/class_map.dart';
import '../../domain/fields/field_plan.dart';
import '../../domain/fields/shapes.dart';
import '../fields/zoom_map.dart';
import '../fields/shape_page.dart';
import '../common/stage.dart';
import '../common/mock.dart';
import '../guide/tour.dart';

part '../fields/parcel_plan_page.dart';
part 'rotation_facts.dart';
part 'rotation_settings_pages.dart';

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

/// The keys of all main crops of a parcel in a season, the largest first.
List<String> _cropsIn(Farm farm, String parcel, int season) {
  final ids = farm.lineage(parcel);
  final areas = <String, int>{};
  for (final c in farm.crops) {
    if (c.season != season || c.kind != CropKind.main) continue;
    final area = ids.fold(0, (sum, id) => sum + c.areaOn(id));
    if (area > 0) {
      areas[cropKey(c.name)] = (areas[cropKey(c.name)] ?? 0) + area;
    }
  }
  return areas.keys.toList()..sort((a, b) => areas[b]!.compareTo(areas[a]!));
}

/// The ares of every main crop of a parcel in a season.
Map<String, Ares> _cropAreas(Farm farm, String parcel, int season) {
  final areas = <String, Ares>{};
  for (final c in farm.crops) {
    if (c.season == season && c.kind == CropKind.main && c.areaOn(parcel) > 0) {
      final key = cropKey(c.name);
      areas[key] = (areas[key] ?? 0) + c.areaOn(parcel);
    }
  }
  return areas;
}

/// The key of the largest main crop of a parcel in every season.
Map<int, String> _historyOf(Farm farm, String parcel) {
  final ids = farm.lineage(parcel);
  int areaOf(Crop c) => ids.fold(0, (sum, id) => sum + c.areaOn(id));
  final mine = [
    for (final c in farm.crops)
      if (c.kind == CropKind.main && areaOf(c) > 0) c,
  ]..sort((a, b) => areaOf(a).compareTo(areaOf(b)));
  return {for (final c in mine) c.season: cropKey(c.name)};
}

SoilCategory? _soilOf(Farm farm, String parcel) {
  final ids = farm.lineage(parcel);
  return farm.soilTests
      .where((x) => ids.contains(x.parcelId))
      .firstOrNull
      ?.category;
}

/// The colour of a crop in the tables and on the map of the rotation.
Color rotationColor(String key) => switch (key) {
  'crops.maize' => const Color(0xFFE5A145),
  'crops.winter_wheat' || 'crops.spring_wheat' => const Color(0xFFECCB6C),
  'crops.winter_barley' || 'crops.spring_barley' => const Color(0xFFC9D880),
  'crops.winter_rape' || 'crops.spring_rape' => const Color(0xFFF5EE7B),
  'crops.sugar_beet' || 'crops.fodder_beet' => const Color(0xFFD99AAE),
  'crops.winter_rye' => const Color(0xFFD6C98B),
  'crops.potato' => const Color(0xFFC9A87C),
  _ => const Color(0xFFA8CDA0),
};

/// Crops threshed or cut with a header.
bool _combined(String key) =>
    groupOf(key) == CropGroup.cereal ||
    const {
      'crops.maize',
      'crops.winter_rape',
      'crops.spring_rape',
      'crops.peas',
      'crops.lupin',
      'crops.soybean',
    }.contains(key);

String _nameOf(String key) => cropCatalog.containsKey(key) ? t(key) : key;

/// A field of a table of crops.
typedef _Cell = ({
  String? key,
  String? text,
  bool marked,
  IconData? icon,
  VoidCallback? tap,
});

/// All crops of a field of the table, or nothing for one or none.
String? _together(List<String> keys) =>
    keys.length < 2 ? null : keys.map(_nameOf).join(' + ');

/// Parcels in rows, seasons in columns.
class _CropTable extends StatelessWidget {
  const _CropTable({
    required this.years,
    required this.parcels,
    required this.cell,
  });

  final List<int> years;
  final List<Parcel> parcels;
  final _Cell Function(int year, Parcel parcel) cell;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = theme.textTheme.labelMedium!.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w800,
    );
    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: 56),
            for (final year in years)
              Expanded(child: Text('$year', style: label)),
          ],
        ),
        for (final p in parcels)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  child: Text(
                    p.name.isEmpty ? p.number : p.name,
                    style: label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                for (final year in years)
                  Expanded(child: _box(context, cell(year, p))),
              ],
            ),
          ),
        gap,
      ],
    );
  }

  Widget _box(BuildContext context, _Cell c) {
    final scheme = Theme.of(context).colorScheme;
    final key = c.key;
    final text = c.text ?? (key == null ? '—' : _nameOf(key));
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Material(
        color: key == null ? scheme.surfaceContainer : rotationColor(key),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: c.marked
              ? BorderSide(color: scheme.tertiary, width: 3)
              : BorderSide(color: scheme.outlineVariant),
        ),
        child: InkWell(
          onTap: c.tap,
          child: SizedBox(
            height: 50,
            child: Stack(
              children: [
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Text(
                      text,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: c.text == null ? 11 : 9.5,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        color: key == null ? scheme.onSurface : Colors.black,
                      ),
                    ),
                  ),
                ),
                if (c.icon != null)
                  Positioned(
                    top: 2,
                    right: 2,
                    child: Icon(
                      c.icon,
                      size: 12,
                      color: key == null ? scheme.onSurface : Colors.black,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A short highlighted remark.
Widget _remark(BuildContext context, String text) => Container(
  margin: const EdgeInsets.only(bottom: 10),
  padding: const EdgeInsets.all(12),
  decoration: BoxDecoration(
    color: Theme.of(context).colorScheme.tertiaryContainer,
    borderRadius: BorderRadius.circular(12),
  ),
  child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
);

void _open(BuildContext context, Farm farm, Widget Function() page) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ListenableBuilder(listenable: farm, builder: (_, _) => page()),
      ),
    );

/// Buttons leading to what the proposals depend on.
Widget _inputs(BuildContext context, Farm farm) => Row(
  children: [
    Expanded(
      child: OutlinedButton(
        onPressed: () =>
            _open(context, farm, () => RotationCropsPage(farm: farm)),
        child: Text(t('rotation.choose_crops')),
      ),
    ),
    const SizedBox(width: 8),
    Expanded(
      child: OutlinedButton(
        onPressed: () => _open(context, farm, () => SoilPage(farm: farm)),
        child: Text(t('rotation.soils')),
      ),
    ),
  ],
);

/// Past crops of every parcel and what could follow them.
class RotationPage extends StatefulWidget {
  const RotationPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<RotationPage> createState() => _RotationState();
}

class _RotationState extends State<RotationPage> {
  Farm get farm => widget.farm;

  /// The parcel whose years a phone shows.
  String? _shown;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) => Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('rotation.title')),
      ),
      body: PageBody(maxWidth: 1100, children: _content(context)),
    ),
  );

  void _plan(BuildContext context, Parcel p, int year) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              ParcelPlanPage(farm: farm, parcel: p.id, season: year),
        ),
      );

  List<Widget> _cards(
    BuildContext context,
    List<Parcel> parcels,
    Map<String, Map<int, String>> history,
  ) {
    final p = parcels.where((p) => p.id == _shown).firstOrNull ?? parcels.first;
    final season = farm.season;
    return [
      if (parcels.length > 1)
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final x in parcels)
              ChoiceChip(
                label: Text(x.name.isEmpty ? x.number : x.name),
                selected: x.id == p.id,
                onSelected: (_) => setState(() => _shown = x.id),
              ),
          ],
        ),
      gap,
      for (var year = season - 1; year <= season + 2; year++)
        _marked(
          year == season,
          InfoCard(
            title: '$year',
            warn: year == season,
            sub: t(
              year < season
                  ? 'rotation.before'
                  : year == season
                  ? 'rotation.now'
                  : 'rotation.choose',
            ),
            trailing: switch (_cropsIn(farm, p.id, year)) {
              [] => '+',
              final keys => keys.map(_nameOf).join(' + '),
            },
            onTap: () => _plan(context, p, year),
          ),
        ),
    ];
  }

  static Widget _marked(bool now, Widget card) =>
      now ? TourMark('rotation.years', child: card) : card;

  List<Widget> _content(BuildContext context) {
    final season = farm.season;
    final theme = Theme.of(context);
    final report = gaec7(season, farm.crops, cropKey, lineage: farm.lineage);
    final parcels = farm.parcels;
    final history = {for (final p in parcels) p.id: _historyOf(farm, p.id)};
    String percent(double v) => '${(v * 100).floor()}%';
    return split(
      context,
      [
        TourMark('rotation.season', child: SeasonPicker(farm: farm)),
        if (parcels.isEmpty)
          Text(t('rotation.no_parcels'))
        else ...[
          if (MediaQuery.sizeOf(context).width < 600)
            ..._cards(context, parcels, history)
          else ...[
            TourMark(
              'rotation.years',
              child: _CropTable(
                years: [for (var y = season - 1; y <= season + 2; y++) y],
                parcels: parcels,
                cell: (year, p) => (
                  key: history[p.id]![year],
                  text: _together(_cropsIn(farm, p.id, year)),
                  marked: year == season,
                  icon: null,
                  tap: () => _plan(context, p, year),
                ),
              ),
            ),
            Text(t('rotation.hint.tap'), style: theme.textTheme.bodySmall),
          ],
        ],
      ],
      [
        for (final p in parcels)
          if (history[p.id]![season - 1] case final last?)
            if (history[p.id]![season - 2] == last &&
                history[p.id]![season] == last)
              _remark(
                context,
                t('rotation.third', {
                  'number': p.number,
                  'crop': _nameOf(last),
                }),
              ),
        TourMark(
          'rotation.notes',
          child: Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: report.met
                    ? theme.colorScheme.tertiary
                    : theme.colorScheme.error,
                width: 2,
              ),
            ),
            color: report.met ? null : theme.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(t('rotation.norm'), style: theme.textTheme.titleMedium),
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
                          'numbers': parcels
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
        ),
        ..._facts(context, farm),
        _inputs(context, farm),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.tune),
          label: Text(t('rotation.settings')),
          onPressed: () =>
              _open(context, farm, () => RotationSettingsPage(farm: farm)),
        ),
      ],
    );
  }
}

/// Which crops may be proposed, by their kind.
class RotationCropsPage extends StatelessWidget {
  const RotationCropsPage({super.key, required this.farm});

  final Farm farm;

  static const _sections = {
    'rotation.section.cereals': {CropGroup.cereal, CropGroup.maize},
    'rotation.section.fodder': {CropGroup.legume, CropGroup.grass},
    'rotation.section.roots': {
      CropGroup.rape,
      CropGroup.beet,
      CropGroup.potato,
    },
    'rotation.section.other': {CropGroup.vegetable, CropGroup.other},
  };

  @override
  Widget build(BuildContext context) {
    final wanted = _wantedOn(farm);
    final breaks = _breaksOn(farm);
    final theme = Theme.of(context);
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('rotation.choose_crops')),
      ),
      body: PageBody(
        children: [
          Text(t('rotation.wanted', {'count': wanted.length})),
          for (final section in _sections.entries) ...[
            gap,
            Text(t(section.key), style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final key in cropCatalog.keys)
                  if (section.value.contains(groupOf(key)))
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
          gap,
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(t('rotation.breaks'), style: theme.textTheme.titleSmall),
                  for (final e in breaks.entries)
                    Row(
                      children: [
                        Expanded(
                          child: Text(t('rotation.group.${e.key.name}')),
                        ),
                        DropdownButton<int>(
                          value: e.value,
                          items: [
                            for (var n = 1; n <= 6; n++)
                              DropdownMenuItem(value: n, child: Text('$n')),
                          ],
                          onChanged: (n) => farm.setRotationBreaks({
                            ...farm.rotationBreaks,
                            e.key.name: n!,
                          }),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
