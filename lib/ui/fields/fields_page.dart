import 'dart:math' as math;

import '../common/kit.dart';

import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../domain/fields/geo.dart';
import '../../domain/fields/models.dart';
import '../../domain/fields/shapes.dart';
import '../../domain/records/treatment.dart';
import '../../l10n/strings.dart';
import 'agency_crops_page.dart';
import '../office/application_import.dart';
import '../office/field_list_import.dart';
import 'crop_form.dart';
import 'field_map.dart';
import 'map_page.dart';
import 'parcel_form.dart';
import '../common/stage.dart';
import '../common/widgets.dart';
import '../records/work_pages.dart';
import '../home/add_sheet.dart';
import '../records/journal_page.dart';
import '../common/mock.dart';
import '../rotation/organise_page.dart';
import '../rotation/rotation_page.dart';
import 'soil_pages.dart';

void _open(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

class SeasonPicker extends StatelessWidget {
  const SeasonPicker({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) {
    Widget chip(int year, String label, [String? tip]) => ChoiceChip(
      label: Text(label),
      tooltip: tip,
      showCheckmark: false,
      selected: year == farm.season,
      onSelected: (_) => farm.setSeason(year),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Wrap(
        spacing: 8,
        children: [
          chip(farm.season - 1, '‹ ${farm.season - 1}', t('season.previous')),
          chip(farm.season, t('season', {'year': farm.season})),
          chip(farm.season + 1, '${farm.season + 1} ›', t('season.next')),
        ],
      ),
    );
  }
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
    final area = formatHectares(parcels.fold(0, (sum, p) => sum + p.area));
    final imports = <(String, IconData, VoidCallback)>[
      if (farm.can('parcel') && farm.can('crop')) ...[
        (
          'import.title',
          Icons.upload_file_outlined,
          () => importApplication(context, farm),
        ),
        (
          'list.title',
          Icons.table_view_outlined,
          () => importFieldList(context, farm),
        ),
      ],
      if (farm.can('crop'))
        (
          'agency.title',
          Icons.cloud_download_outlined,
          () => _open(context, AgencyCropsPage(farm: farm)),
        ),
    ];
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('fields.title')),
        actions: [TourButton('fields', farm: farm)],
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final map = FieldMap.possible(farm)
              ? TourMark(
                  'fields.map',
                  child: FieldMap(
                    farm: farm,
                    height: box.maxWidth >= 900 ? 420 : 200,
                    onTap: () => _open(context, MapPage(farm: farm)),
                  ),
                )
              : null;
          // the map beside the list where both fit
          final beside = map != null && box.maxWidth >= 900;
          final list = <Widget>[
            if (parcels.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(t('fields.empty'), textAlign: TextAlign.center),
              )
            else if (active.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(t('fields.no_crops'), textAlign: TextAlign.center),
              ),
            for (final crop in active) _CropCard(farm: farm, crop: crop),
            Head(t('fields.see')),
            Pairs(
              children: [
                for (final (id, icon, label, page)
                    in <(String, Object, String, Widget)>[
                      ('open_map', 'map', t('map.title'), MapPage(farm: farm)),
                      (
                        'rotation',
                        'seed',
                        t('rotation.title'),
                        RotationPage(farm: farm),
                      ),
                      (
                        'journal',
                        'receipt',
                        t('nav.journal'),
                        JournalPage(farm: farm),
                      ),
                      ('soil', 'field', t('soil.title'), SoilPage(farm: farm)),
                      (
                        'organise',
                        Icons.route_outlined,
                        t('organise.title'),
                        OrganisePage(farm: farm),
                      ),
                    ])
                  TourMark(
                    'fields.$id',
                    child: MenuTile(
                      icon: icon,
                      label: label,
                      onTap: () => _open(
                        context,
                        ListenableBuilder(
                          listenable: farm,
                          builder: (_, _) => page,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (farm.can('parcel') || farm.can('crop')) ...[
              Head(t('fields.add')),
              Pairs(
                children: [
                  if (farm.can('parcel'))
                    TourMark(
                      'fields.parcel',
                      child: MenuTile(
                        icon: 'field',
                        label: t('fields.add_parcel'),
                        onTap: () => _open(context, ParcelForm(farm: farm)),
                      ),
                    ),
                  if (farm.can('crop') && parcels.isNotEmpty)
                    TourMark(
                      'fields.crop',
                      child: MenuTile(
                        icon: 'seed',
                        label: t('fields.add_crop'),
                        onTap: () => _open(context, CropForm(farm: farm)),
                      ),
                    ),
                ],
              ),
            ],
            if (imports.isNotEmpty)
              LinkRow(
                label: t('fields.load'),
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  showDragHandle: true,
                  builder: (sheet) => SafeArea(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final (key, icon, run) in imports)
                          ListTile(
                            leading: Icon(icon),
                            title: Text(t(key)),
                            onTap: () {
                              Navigator.pop(sheet);
                              run();
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            if (parcels.isNotEmpty)
              Fold(
                title: t('fields.parcels_n', {'count': parcels.length}),
                // nothing grows yet: the parcels are what there is to see
                open: active.isEmpty,
                children: [
                  for (final parcel in parcels)
                    _ParcelRow(farm: farm, parcel: parcel, all: crops),
                ],
              ),
          ];
          return PageBody(
            maxWidth: beside ? 1200 : 720,
            children: [
              Text(t('fields.total', {'area': area})),
              SeasonPicker(farm: farm),
              if (beside)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: list,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          map,
                          if (farm.can('crop') && parcels.isNotEmpty)
                            FilledButton(
                              onPressed: () =>
                                  _open(context, CropForm(farm: farm)),
                              child: Text(t('shape.pick')),
                            ),
                        ],
                      ),
                    ),
                  ],
                )
              else
                ...list,
            ],
          );
        },
      ),
      bottomNavigationBar: Navigator.canPop(context)
          ? const FormFooter()
          : null,
    );
  }
}

/// Field colours as on the map of the mockups, by the name of the crop.
Color cropColor(String name) {
  const known = {
    'rzepak': Color(0xFFEFE06A),
    'pszen': Color(0xFF8DBF6A),
    'kukury': Color(0xFFE2B84F),
    'jęczm': Color(0xFFB9A37C),
    'żyto': Color(0xFFD6C98B),
    'burak': Color(0xFFC98BA0),
    'ziemni': Color(0xFFC9A87C),
  };
  final lower = name.toLowerCase();
  for (final e in known.entries) {
    if (lower.contains(e.key)) return e.value;
  }
  return const Color(0xFFA8CDA0);
}

class _CropCard extends StatelessWidget {
  const _CropCard({required this.farm, required this.crop});

  final Farm farm;
  final Crop crop;

  @override
  Widget build(BuildContext context) {
    final parcels = {for (final p in farm.allParcels) p.id: p};
    final here = [for (final part in crop.parts) ?parcels[part.parcelId]];
    final from = harvestAllowedFrom(farm.treatmentsOf(crop.id));
    final next = cropSteps(farm, crop).where((s) => !s.done).firstOrNull;
    final notes = [
      t('fields.parcel', {'numbers': here.map((p) => p.number).join(', ')}),
      if (crop.kind != CropKind.main) t('crop.kind.${crop.kind.name}'),
      if (from != null && from.isAfter(farm.today))
        t('treatment.harvest_from', {'date': formatDate(from)}),
      if (next != null)
        t('fields.next', {'what': next.title, 'date': formatDate(next.date)}),
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: CustomPaint(
          size: const Size.square(44),
          painter: _Shape(
            here.isEmpty ? '' : here.first.outline,
            cropColor(crop.name),
            Theme.of(context).colorScheme.onSurface,
          ),
        ),
        title: Text(
          [
            crop.plotLabel,
            crop.name,
            '${formatHectares(crop.area)} ha',
          ].where((s) => s.isNotEmpty).join(' · '),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        subtitle: Text(notes.join('\n')),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _open(context, WorkPage(farm: farm, cropId: crop.id)),
      ),
    );
  }
}

/// The outline of a parcel, or a plain field shape while it is not fetched.
class _Shape extends CustomPainter {
  const _Shape(this.outline, this.color, this.edge);

  final String outline;
  final Color color, edge;

  @override
  void paint(Canvas canvas, Size size) {
    final rings = outline.isEmpty
        ? const <List<GeoPoint>>[]
        : parseOutline(outline);
    var points = const [
      Offset(8, 6),
      Offset(46, 2),
      Offset(42, 50),
      Offset(3, 46),
    ];
    if (rings.isNotEmpty && rings.first.length > 2) {
      final ring = rings.first;
      final lats = ring.map((p) => p.lat);
      final lons = ring.map((p) => p.lon);
      final south = lats.reduce(math.min), north = lats.reduce(math.max);
      final west = lons.reduce(math.min), east = lons.reduce(math.max);
      // a degree of longitude is shorter than one of latitude
      final squeeze = math.cos(south * math.pi / 180);
      final width = (east - west) * squeeze, height = north - south;
      final scale = (size.width - 4) / math.max(width, height);
      final left = (size.width - width * scale) / 2;
      final top = (size.height - height * scale) / 2;
      points = [
        for (final p in ring)
          Offset(
            left + (p.lon - west) * squeeze * scale,
            top + (north - p.lat) * scale,
          ),
      ];
    }
    final path = Path()..addPolygon(points, true);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Shape old) =>
      old.outline != outline || old.color != color || old.edge != edge;
}

class _ParcelRow extends StatelessWidget {
  const _ParcelRow({
    required this.farm,
    required this.parcel,
    required this.all,
  });

  final Farm farm;
  final Parcel parcel;
  final List<Crop> all;

  @override
  Widget build(BuildContext context) {
    final used = peakUsage(
      parcel.id,
      all.where((c) => c.season == farm.season),
    );
    final subtitle = [
      '${formatHectares(parcel.area)} ha',
      parcel.name,
      parcel.precinct,
      parcel.commune,
      parcel.soil,
      if (parseOutline(parcel.excluded) case final ground
          when ground.isNotEmpty)
        t('area.excluded', {'area': formatArea(areaOf(ground))}),
      if (parcel.usable < parcel.area)
        t('area.arable', {'area': formatArea(parcel.usable * 100)}),
      if (used > 0 && used < parcel.usable)
        t('area.free', {'area': formatArea((parcel.usable - used) * 100)}),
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
            subtitle: Text(subtitle),
            trailing: !(farm.can('crop'))
                ? null
                : IconButton(
                    tooltip: '${t('crop.add')}: ${parcel.number}',
                    icon: const Icon(Icons.add),
                    onPressed: () => _open(
                      context,
                      CropForm(farm: farm, parcelId: parcel.id),
                    ),
                  ),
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
        ],
      ),
    );
  }
}
