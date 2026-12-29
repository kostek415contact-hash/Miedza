import 'application_import.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../domain/geo.dart';
import '../domain/models.dart';
import '../domain/treatment.dart';
import '../l10n/strings.dart';
import 'crop_form.dart';
import 'deadline_pages.dart';
import 'map_page.dart';
import 'parcel_form.dart';
import 'treatment_form.dart';
import 'widgets.dart';
import 'work_pages.dart';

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
    final theme = Theme.of(context);
    final today = farm.today;
    final limit = DateTime(today.year, today.month, today.day + 7);
    // overdue reports come first, as the list is in the order of dates
    final urgent = farm.dueDates
        .where(
          (d) =>
              !d.date.isAfter(limit) &&
              (d.key == 'due.report' || !d.date.isBefore(today)),
        )
        .firstOrNull;
    final area = formatHectares(parcels.fold(0, (sum, p) => sum + p.area));
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('fields.title')),
            Text(
              '${t('weekday.${today.weekday}')}, ${today.day} '
              '${t('month.${today.month}')} · $area ha',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          if (farm.can('parcel') && farm.can('crop'))
            IconButton(
              tooltip: t('import.title'),
              icon: const Icon(Icons.upload_file_outlined),
              onPressed: () => importApplication(context, farm),
            ),
          IconButton(
            tooltip: t('map.title'),
            icon: const Icon(Icons.map_outlined),
            onPressed: () => _open(context, MapPage(farm: farm)),
          ),
        ],
      ),
      body: PageBody(
        children: [
          SeasonPicker(farm: farm),
          if (urgent != null)
            Card(
              color: theme.colorScheme.tertiaryContainer,
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: Icon(
                  Icons.notifications_active_outlined,
                  color: theme.colorScheme.tertiary,
                ),
                title: Text(
                  t(urgent.key, urgent.args),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(formatDate(urgent.date)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, DeadlinesPage(farm: farm)),
              ),
            )
          else ...[
            OutlinedButton.icon(
              onPressed: () => _open(context, DeadlinesPage(farm: farm)),
              icon: const Icon(Icons.event),
              label: Text(
                soon(farm) == 0
                    ? t('due.title')
                    : '${t('due.title')} (${soon(farm)})',
              ),
            ),
            gap,
          ],
          if (parcels.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text(t('fields.empty'), textAlign: TextAlign.center),
            )
          else if (active.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(t('fields.no_crops'), textAlign: TextAlign.center),
            ),
          for (var i = 0; i < active.length; i++)
            _CropCard(farm: farm, crop: active[i], actions: i == 0),
          if (parcels.isNotEmpty) ...[
            if (farm.can('crop'))
              FilledButton(
                onPressed: () => _open(context, CropForm(farm: farm)),
                child: Text(t('crop.add')),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
              child: Text(
                t('fields.parcels'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final parcel in parcels)
              _ParcelRow(farm: farm, parcel: parcel, all: crops),
          ],
          if (farm.can('parcel'))
            OutlinedButton(
              onPressed: () => _open(context, ParcelForm(farm: farm)),
              child: Text(t('parcel.add')),
            ),
        ],
      ),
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
  const _CropCard({
    required this.farm,
    required this.crop,
    required this.actions,
  });

  final Farm farm;
  final Crop crop;

  /// Quick buttons, on the first card only.
  final bool actions;

  @override
  Widget build(BuildContext context) {
    final parcels = {for (final p in farm.allParcels) p.id: p};
    final here = [for (final part in crop.parts) ?parcels[part.parcelId]];
    final from = harvestAllowedFrom(farm.treatmentsOf(crop.id));
    final next = cropSteps(farm, crop).where((s) => !s.done).firstOrNull;
    final notes = [
      '${here.map((p) => p.number).join(', ')} · ${formatHectares(crop.area)} ha',
      if (crop.kind != CropKind.main) t('crop.kind.${crop.kind.name}'),
      if (from != null && from.isAfter(farm.today))
        t('treatment.harvest_from', {'date': formatDate(from)}),
      if (next != null)
        t('fields.next', {'what': next.title, 'date': formatDate(next.date)}),
    ];
    final soft = Theme.of(context).colorScheme.secondaryContainer;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(context, CropForm(farm: farm, crop: crop)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CustomPaint(
                    size: const Size.square(52),
                    painter: _Shape(
                      here.isEmpty ? '' : here.first.outline,
                      cropColor(crop.name),
                      Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          [
                            crop.plotLabel,
                            crop.name,
                          ].where((s) => s.isNotEmpty).join(' · '),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(notes.join('\n')),
                      ],
                    ),
                  ),
                ],
              ),
              if (actions) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () => _open(
                          context,
                          TreatmentForm(farm: farm, cropId: crop.id),
                        ),
                        child: Text(t('fields.spray')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonal(
                        style: FilledButton.styleFrom(backgroundColor: soft),
                        onPressed: () => _open(
                          context,
                          WorkPage(farm: farm, cropId: crop.id),
                        ),
                        child: Text(t('fields.details')),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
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
