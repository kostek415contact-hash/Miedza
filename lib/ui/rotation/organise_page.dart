import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../domain/records/field_work.dart';
import '../../domain/fields/geo.dart';
import '../../domain/records/machine_export.dart';
import '../../domain/fields/models.dart';
import '../../domain/rotation/organise.dart';
import '../../domain/records/records_pdf.dart';
import '../../l10n/strings.dart';
import '../records/records_page.dart';
import 'rotation_page.dart' show cropKey;
import '../common/stage.dart';
import '../common/widgets.dart';
import '../fields/zoom_map.dart';

/// Where the yard is, as the farmer tapped it on the map.
GeoPoint? homeOf(Farm farm) {
  final r = farm.rotationRule('home');
  final lat = r['lat'] as num?, lon = r['lon'] as num?;
  return lat == null || lon == null
      ? null
      : (lat: lat.toDouble(), lon: lon.toDouble());
}

List<Crop> _mainCrops(Farm farm) => [
  for (final c in farm.crops)
    if (c.season == farm.season && c.kind == CropKind.main) c,
];

Parcel? _parcelOf(Farm farm, String id) =>
    farm.allParcels.where((p) => p.id == id).firstOrNull;

String _number(Farm farm, String id) => _parcelOf(farm, id)?.number ?? '?';

String _name(String key) => key.startsWith('crops.') ? t(key) : key;

bool _sown(Farm farm, Crop c) =>
    c.sownOn != null ||
    farm.worksOf(c.id).any((w) => w.done && w.kind == WorkKind.sowing);

/// One job for every parcel a crop of [stage] still waits on.
List<Job> jobsOf(Farm farm, Stage stage) => [
  for (final c in _mainCrops(farm))
    if (switch (stage) {
      Stage.plough =>
        !c.ended &&
            !_sown(farm, c) &&
            !farm
                .worksOf(c.id)
                .any((w) => w.done && w.kind == WorkKind.ploughing),
      Stage.sow => !c.ended && !_sown(farm, c),
      Stage.harvest => !c.ended,
    })
      for (final part in c.parts)
        (
          parcel: part.parcelId,
          crop: cropKey(c.name),
          area: part.area,
          at: centreOf(
            parseOutline(_parcelOf(farm, part.parcelId)?.outline ?? ''),
          ),
        ),
];

void _open(BuildContext context, Farm farm, Widget Function() page) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            ListenableBuilder(listenable: farm, builder: (_, _) => page()),
      ),
    );

Scaffold _page(String title, List<Widget> children) => Scaffold(
  bottomNavigationBar: const FormFooter(),
  appBar: AppBar(automaticallyImplyLeading: false, title: Text(title)),
  body: PageBody(children: children),
);

/// The work of the season seen as a whole.
class OrganisePage extends StatelessWidget {
  const OrganisePage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => _page(t('organise.title'), [
    for (final (key, icon, page) in <(String, IconData, Widget Function())>[
      ('organise.queue', Icons.route_outlined, () => QueuePage(farm: farm)),
      (
        'organise.stores',
        Icons.warehouse_outlined,
        () => StoresPage(farm: farm),
      ),
      (
        'organise.application',
        Icons.description_outlined,
        () => ApplicationPlanPage(farm: farm),
      ),
      ('organise.compare', Icons.compare_arrows, () => ComparePage(farm: farm)),
      (
        'organise.export',
        Icons.agriculture,
        () => MachineExportPage(farm: farm),
      ),
    ])
      Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(t(key)),
          subtitle: Text(t('$key.hint')),
          onTap: () => _open(context, farm, page),
        ),
      ),
  ]);
}

/// The order of ploughing, sowing and harvest.
class QueuePage extends StatefulWidget {
  const QueuePage({super.key, required this.farm});

  final Farm farm;

  @override
  State<QueuePage> createState() => _QueueState();
}

class _QueueState extends State<QueuePage> {
  Stage _stage = Stage.sow;

  @override
  Widget build(BuildContext context) {
    final farm = widget.farm;
    final home = homeOf(farm);
    final (jobs, metres) = workQueue(_stage, jobsOf(farm, _stage), home: home);
    final all = [
      for (final p in farm.parcels) ...parseOutline(p.outline).expand((r) => r),
    ];
    return _page(t('organise.queue'), [
      Wrap(
        spacing: 6,
        children: [
          for (final s in Stage.values)
            ChoiceChip(
              label: Text(t('organise.stage.${s.name}')),
              selected: s == _stage,
              onSelected: (_) => setState(() => _stage = s),
            ),
        ],
      ),
      gap,
      if (jobs.isEmpty)
        Text(t('organise.queue.empty'))
      else ...[
        for (final (i, j) in jobs.indexed)
          Card(
            child: ListTile(
              leading: CircleAvatar(child: Text('${i + 1}')),
              title: Text(
                '${_name(j.crop)} · '
                '${t('parcel.title', {'number': _number(farm, j.parcel)})}',
              ),
              subtitle: Text('${formatHectares(j.area)} ha'),
            ),
          ),
        if (metres > 0)
          Text(
            t('organise.queue.way', {
              'km': (metres / 1000).toStringAsFixed(1).replaceAll('.', ','),
            }),
          ),
      ],
      gap,
      Text(t(home == null ? 'organise.home.set' : 'organise.home.change')),
      if (all.isNotEmpty)
        SizedBox(
          height: 260,
          child: ZoomMap(
            fit: [...all, ?home],
            onTap: farm.can('preset')
                ? (at, view) {
                    final p = view.fromCanvas(at.dx, at.dy);
                    farm.setRotationRule('home', {'lat': p.lat, 'lon': p.lon});
                  }
                : null,
            overlay: (view) => CustomPaint(
              painter: _QueuePainter(
                view,
                [for (final p in farm.parcels) parseOutline(p.outline)],
                [for (final j in jobs) ?j.at],
              ),
              child: home == null
                  ? null
                  : Stack(
                      children: [
                        Positioned(
                          left: view.toCanvas(home).$1 - 16,
                          top: view.toCanvas(home).$2 - 16,
                          child: const Icon(
                            Icons.home,
                            size: 32,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
    ]);
  }
}

/// The parcels, and the jobs numbered in their order.
class _QueuePainter extends CustomPainter {
  const _QueuePainter(this.view, this.parcels, this.stops);

  final MapView view;
  final List<List<List<GeoPoint>>> parcels;
  final List<GeoPoint> stops;

  @override
  void paint(Canvas canvas, Size size) {
    Offset on(GeoPoint p) {
      final (x, y) = view.toCanvas(p);
      return Offset(x, y);
    }

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white;
    for (final rings in parcels) {
      for (final ring in rings) {
        canvas.drawPath(
          Path()..addPolygon([for (final p in ring) on(p)], true),
          line,
        );
      }
    }
    for (final (i, at) in stops.indexed) {
      final number = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: const TextStyle(color: Colors.black, fontSize: 13),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.drawCircle(on(at), 11, Paint()..color = Colors.white);
      number
        ..paint(canvas, on(at) - Offset(number.width / 2, number.height / 2))
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_QueuePainter old) => true;
}

/// What the season should bring against what is promised and what fits.
class StoresPage extends StatelessWidget {
  const StoresPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) {
    final areas = <String, Ares>{};
    for (final c in _mainCrops(farm)) {
      final key = cropKey(c.name);
      areas[key] = (areas[key] ?? 0) + c.area;
    }
    Widget field(String key, String name, String label) => Expanded(
      child: TextFormField(
        key: ValueKey('$key.$name'),
        initialValue: _show(farm.rotationRule('crop:$key')[name] as num?),
        enabled: farm.can('preset'),
        keyboardType: decimalKeyboard,
        inputFormatters: decimalInput,
        decoration: InputDecoration(labelText: t(label), suffixText: 't'),
        onChanged: (text) => farm.setRotationRule('crop:$key', {
          name: double.tryParse(text.replaceAll(',', '.')),
        }),
      ),
    );
    return _page(t('organise.stores'), [
      if (areas.isEmpty) Text(t('organise.none')),
      for (final MapEntry(key: key, value: area) in areas.entries)
        () {
          final rule = farm.rotationRule('crop:$key');
          final perHa = (rule['yield'] as num?)?.toDouble();
          final expected = perHa == null ? null : perHa * area / 100;
          final contract = (rule['contract'] as num?)?.toDouble();
          final store = (rule['store'] as num?)?.toDouble();
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${_name(key)} · ${formatHectares(area)} ha',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Row(
                    children: [
                      field(key, 'yield', 'organise.yield'),
                      const SizedBox(width: 8),
                      field(key, 'contract', 'organise.contract'),
                      const SizedBox(width: 8),
                      field(key, 'store', 'organise.store'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (expected == null)
                    Text(t('organise.no_yield'))
                  else
                    Text(
                      t('organise.expected', {
                        'tonnes': formatAmount(expected),
                      }),
                    ),
                  if (expected != null && contract != null && contract > 0)
                    Text(
                      t(
                        expected < contract
                            ? 'organise.short'
                            : 'organise.over',
                        {'tonnes': formatAmount((expected - contract).abs())},
                      ),
                    ),
                  if (expected != null && store != null && store > 0)
                    Text(
                      expected <= store
                          ? t('organise.fits')
                          : t('organise.too_much', {
                              'tonnes': formatAmount(expected - store),
                            }),
                    ),
                ],
              ),
            ),
          );
        }(),
    ]);
  }

  static String _show(num? v) => v == null ? '' : '$v'.replaceAll('.', ',');
}

/// The crops of the season laid out to be copied into the application.
class ApplicationPlanPage extends StatelessWidget {
  const ApplicationPlanPage({super.key, required this.farm});

  final Farm farm;

  List<List<String>> get _rows {
    final rows = [
      for (final c in _mainCrops(farm))
        for (final part in c.parts)
          [
            _number(farm, part.parcelId),
            _parcelOf(farm, part.parcelId)?.cadastralId ?? '',
            _name(cropKey(c.name)),
            formatHectares(part.area),
            {
              for (final d in farm.declarations)
                if (d.season == farm.season && d.parcelId == part.parcelId)
                  for (final s in d.schemes) t('scheme.${s.name}'),
            }.join(', '),
          ],
    ];
    return rows..sort((a, b) => a.first.compareTo(b.first));
  }

  List<String> get _header => [
    t('duty.folder.parcel'),
    t('spot.pdf.cadastral'),
    t('organise.crop'),
    'ha',
    t('organise.schemes'),
  ];

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    String cell(String s) => '"${s.replaceAll('"', '""')}"';
    return _page(t('organise.application'), [
      if (rows.isEmpty) Text(t('organise.none')),
      for (final r in rows)
        Card(
          child: ListTile(
            title: Text('${r[0]} · ${r[2]} · ${r[3]} ha'),
            subtitle: Text([r[1], r[4]].where((s) => s.isNotEmpty).join('\n')),
          ),
        ),
      if (rows.isNotEmpty) ...[
        FilledButton.icon(
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: Text(t('organise.pdf')),
          onPressed: () => savePdf(
            context,
            name: 'miedza-plan-${farm.season}',
            title: '${t('organise.application')} ${farm.season}',
            sections: <PdfSection>[(title: '', header: _header, rows: rows)],
          ),
        ),
        gap,
        OutlinedButton.icon(
          icon: const Icon(Icons.table_chart_outlined),
          label: Text(t('organise.csv')),
          onPressed: () => saveToFile(
            context,
            'miedza-plan-${farm.season}.csv',
            utf8.encode(
              '\uFEFF${[_header, ...rows].map((r) => r.map(cell).join(';')).join('\r\n')}',
            ),
          ),
        ),
      ],
    ]);
  }
}

/// The plan as it was kept against what was sown and harvested.
class ComparePage extends StatelessWidget {
  const ComparePage({super.key, required this.farm});

  final Farm farm;

  List<({String parcel, String crop, int area, bool sown, bool ended})>
  get _grown => [
    for (final c in _mainCrops(farm))
      for (final part in c.parts)
        (
          parcel: part.parcelId,
          crop: cropKey(c.name),
          area: part.area,
          sown: _sown(farm, c),
          ended: c.ended,
        ),
  ];

  void _keep() => farm.setRotationRule('plan:${farm.season}', {
    'kept': farm.today.toIso8601String().substring(0, 10),
    'rows': [
      for (final g in _grown)
        {'parcel': g.parcel, 'crop': g.crop, 'area': g.area},
    ],
  });

  @override
  Widget build(BuildContext context) {
    final rule = farm.rotationRule('plan:${farm.season}');
    final kept = DateTime.tryParse('${rule['kept']}');
    final lines = compare([
      for (final r in rule['rows'] as List? ?? const [])
        (
          parcel: '${(r as Map)['parcel']}',
          crop: '${r['crop']}',
          area: r['area'] as int,
        ),
    ], _grown);
    return _page(t('organise.compare'), [
      Text(
        kept == null
            ? t('organise.compare.none')
            : t('organise.compare.kept', {'date': formatDate(kept)}),
      ),
      gap,
      if (kept != null)
        for (final l in lines)
          Card(
            child: ListTile(
              leading: Icon(
                l.planned == l.grown
                    ? Icons.check_circle_outline
                    : Icons.change_circle_outlined,
              ),
              title: Text(
                '${_name(l.crop)} · '
                '${t('parcel.title', {'number': _number(farm, l.parcel)})}',
              ),
              subtitle: Text(
                [
                  t('organise.compare.areas', {
                    'planned': formatHectares(l.planned),
                    'grown': formatHectares(l.grown),
                  }),
                  if (l.ended)
                    t('organise.compare.ended')
                  else if (l.sown)
                    t('organise.compare.sown')
                  else
                    t('organise.compare.waiting'),
                  for (final c in _mainCrops(farm))
                    if (cropKey(c.name) == l.crop &&
                        c.areaOn(l.parcel) > 0 &&
                        c.yieldPerHa.isNotEmpty)
                      t('organise.compare.yield', {'yield': c.yieldPerHa}),
                ].join(' · '),
              ),
            ),
          ),
      if (farm.can('preset'))
        FilledButton.icon(
          icon: const Icon(Icons.push_pin_outlined),
          label: Text(
            t(kept == null ? 'organise.keep' : 'organise.keep.again'),
          ),
          onPressed: _grown.isEmpty
              ? null
              : () async {
                  if (kept != null &&
                      !await confirm(
                        context,
                        t('organise.keep.again'),
                        t('organise.keep.ask'),
                        t('organise.keep.again'),
                      )) {
                    return;
                  }
                  _keep();
                },
        ),
    ]);
  }
}

/// Borders of the parcels and a first guidance line, as files for a tractor.
class MachineExportPage extends StatelessWidget {
  const MachineExportPage({super.key, required this.farm});

  final Farm farm;

  Future<void> _save(BuildContext context) async {
    final archive = Archive();
    final lines = <(String, (GeoPoint, GeoPoint))>[];
    final used = <String>{};
    for (final p in farm.parcels) {
      final rings = parseOutline(p.outline);
      if (rings.isEmpty) continue;
      final base = p.number.replaceAll(RegExp(r'[^0-9A-Za-z]+'), '-');
      var name = base;
      for (var i = 2; !used.add(name); i++) {
        name = '$base-$i';
      }
      archive.addFile(
        ArchiveFile.string('granice/$name.kml', borderKml(name, rings)),
      );
      if (longestSide(rings.first) case final line?) lines.add((name, line));
    }
    archive.addFile(ArchiveFile.string('linie.kml', linesKml(lines)));
    await saveToFile(
      context,
      'miedza-granice.zip',
      ZipEncoder().encodeBytes(archive),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = farm.parcels.where((p) => p.outline.isNotEmpty).length;
    return _page(t('organise.export'), [
      Text(t('organise.export.what')),
      gap,
      Text(t('organise.export.count', {'count': ready})),
      FilledButton.icon(
        icon: const Icon(Icons.download),
        label: Text(t('organise.export.save')),
        onPressed: ready == 0 ? null : () => _save(context),
      ),
    ]);
  }
}
