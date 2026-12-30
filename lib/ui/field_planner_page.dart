part of 'rotation_page.dart';

/// The wish list of crops, the parcels cut up to meet it, and the way in to
/// every parcel.
class FieldPlannerPage extends StatefulWidget {
  const FieldPlannerPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<FieldPlannerPage> createState() => _FieldPlannerPageState();
}

class _FieldPlannerPageState extends State<FieldPlannerPage> {
  Farm get farm => widget.farm;

  late int _season = farm.season + 1;

  /// Crop key to the hectares wished for.
  final _wanted = <String, TextEditingController>{};
  final _least = TextEditingController(text: formatHectares(30));
  FieldPlan? _plan;
  var _marking = false;

  List<Crop> _mains(int season) => [
    for (final c in farm.crops)
      if (c.season == season && c.kind == CropKind.main) c,
  ];

  @override
  void initState() {
    super.initState();
    // what grows already, or grew last, is where the wishes start
    var grown = _mains(_season);
    if (grown.isEmpty) grown = _mains(farm.season);
    final areas = <String, int>{};
    for (final c in grown) {
      final key = cropKey(c.name);
      if (cropCatalog.containsKey(key)) {
        areas[key] = (areas[key] ?? 0) + c.area;
      }
    }
    for (final e in areas.entries) {
      _wanted[e.key] = TextEditingController(text: formatHectares(e.value));
    }
  }

  @override
  void dispose() {
    for (final c in [..._wanted.values, _least]) {
      c.dispose();
    }
    super.dispose();
  }

  List<Parcel> get _drawn => [
    for (final p in farm.parcels)
      if (p.outline.isNotEmpty) p,
  ];

  /// The two ends of the edge one drives in over.
  static List<GeoPoint> _accessOf(Parcel p) => [
    for (final pair in p.access.split(','))
      if (pair.split(' ') case [final lon, final lat])
        if ((double.tryParse(lat), double.tryParse(lon)) case (
          final lat?,
          final lon?,
        ))
          (lat: lat, lon: lon),
  ];

  List<PlanField> get _fields => [
    for (final p in _drawn)
      PlanField(
        id: p.id,
        area: p.usable,
        ground: parseOutline(p.eligible.isEmpty ? p.outline : p.eligible),
        classes: [for (final s in readClassMap(p.classMap)) (s.name, s.rings)],
        history: _historyOf(farm, p.id),
        access: switch (_accessOf(p)) {
          [final a, final b] => (a, b),
          _ => null,
        },
        before: {
          for (final c in _mains(_season))
            if (c.areaOn(p.id) > 0) cropKey(c.name),
        },
      ),
  ];

  void _lay() {
    final wanted = <String, Ares>{};
    for (final e in _wanted.entries) {
      final area = parseHectares(e.value.text);
      if (area != null && area > 0) wanted[e.key] = area;
    }
    setState(
      () => _plan = planFields(
        season: _season,
        fields: _fields,
        wanted: wanted,
        least: parseHectares(_least.text) ?? 30,
      ),
    );
  }

  /// Takes the edge nearest to the tap as the way into its parcel; a second tap
  /// on it takes the mark away.
  void _mark(Offset at, MapView view) {
    Offset on(GeoPoint p) {
      final (x, y) = view.toCanvas(p);
      return Offset(x, y);
    }

    (Parcel, GeoPoint, GeoPoint)? best;
    var near = 30.0;
    for (final p in _drawn) {
      for (final ring in parseOutline(p.outline)) {
        for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
          final a = on(ring[j]), d = on(ring[i]) - a;
          if (d.distanceSquared == 0) continue;
          final share =
              (((at - a).dx * d.dx + (at - a).dy * d.dy) / d.distanceSquared)
                  .clamp(0.0, 1.0);
          final off = (at - a - d * share).distance;
          if (off < near) {
            near = off;
            best = (p, ring[j], ring[i]);
          }
        }
      }
    }
    if (best == null) return;
    final (parcel, a, b) = best;
    final edge = '${a.lon} ${a.lat},${b.lon} ${b.lat}';
    farm.saveParcel(
      Parcel.fromJson(parcel.id, {
        ...parcel.toJson(),
        'access': parcel.access == edge ? '' : edge,
      }),
    );
    setState(() => _plan = null);
  }

  /// Parcels of the plan which have a main crop in the season already.
  List<String> get _sown => [
    for (final p in _drawn)
      if (_plan!.pieces.any((x) => x.field == p.id) &&
          _mains(_season).any((c) => c.areaOn(p.id) > 0))
        p.number,
  ];

  void _save() {
    for (final piece in _plan!.pieces) {
      farm.saveCrop(
        Crop(
          id: Store.newId(),
          name: t(piece.crop),
          season: _season,
          eppo: cropCatalog[piece.crop] ?? '',
          shape: outlineText(piece.shape),
          parts: [CropPart(piece.field, piece.area)],
        ),
      );
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t('planner.saved', {'season': _season}))),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parcels = _drawn;
    final numbers = {for (final p in farm.parcels) p.id: p.number};
    final plan = _plan;
    return Scaffold(
      appBar: AppBar(title: Text(t('planner.title'))),
      body: Column(
        children: [
          if (parcels.isNotEmpty)
            SizedBox(
              height: 300,
              child: ZoomMap(
                ortho: false,
                fit: [
                  for (final p in parcels)
                    ...parseOutline(p.outline).expand((r) => r),
                ],
                onTap: _marking ? _mark : null,
                overlay: (view) => CustomPaint(
                  painter: _PlannerPainter(view, [
                    for (final p in parcels)
                      (p.number, parseOutline(p.outline), _accessOf(p)),
                  ], plan?.pieces ?? const []),
                ),
              ),
            ),
          Expanded(
            child: PageBody(
              children: [
                if (parcels.isEmpty) Text(t('planner.no_parcels')),
                if (farm.can('parcel'))
                  SwitchListTile(
                    title: Text(t('planner.access')),
                    subtitle: Text(t('planner.access_note')),
                    value: _marking,
                    onChanged: (v) => setState(() => _marking = v),
                  ),
                SegmentedButton<int>(
                  segments: [
                    for (final year in [farm.season, farm.season + 1])
                      ButtonSegment(
                        value: year,
                        label: Text(t('season', {'year': year})),
                      ),
                  ],
                  selected: {_season},
                  onSelectionChanged: (v) => setState(() {
                    _season = v.first;
                    _plan = null;
                  }),
                ),
                gap,
                for (final MapEntry(:key, :value) in _wanted.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Icon(Icons.square, color: rotationColor(key)),
                        const SizedBox(width: 8),
                        Expanded(child: Text(t(key))),
                        SizedBox(
                          width: 110,
                          child: TextField(
                            controller: value,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(suffixText: 'ha'),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: t('planner.remove'),
                          onPressed: () => setState(() {
                            _wanted.remove(key);
                            _plan = null;
                          }),
                        ),
                      ],
                    ),
                  ),
                PopupMenuButton<String>(
                  onSelected: (key) =>
                      setState(() => _wanted[key] = TextEditingController()),
                  itemBuilder: (_) => [
                    for (final key in cropCatalog.keys)
                      if (!_wanted.containsKey(key) &&
                          groupOf(key) != CropGroup.fruit)
                        PopupMenuItem(value: key, child: Text(t(key))),
                  ],
                  child: ListTile(
                    leading: const Icon(Icons.add),
                    title: Text(t('planner.add')),
                  ),
                ),
                TextField(
                  controller: _least,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: t('planner.least'),
                    suffixText: 'ha',
                  ),
                ),
                gap,
                Text(
                  t('planner.usable', {
                    'area': formatHectares(
                      parcels.fold(0, (sum, p) => sum + p.usable),
                    ),
                  }),
                ),
                FilledButton.icon(
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(t('planner.lay')),
                  onPressed: parcels.isEmpty || _wanted.isEmpty ? null : _lay,
                ),
                if (plan != null) ...[
                  gap,
                  for (final e in plan.missing.entries)
                    Text(
                      t('planner.missing', {
                        'crop': t(e.key),
                        'area': formatArea(e.value * 100),
                      }),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  for (final p in parcels)
                    if (plan.pieces.any((x) => x.field == p.id) ||
                        plan.idle.containsKey(p.id))
                      Card(
                        child: ListTile(
                          title: Text(
                            t('parcel.title', {'number': numbers[p.id]!}),
                          ),
                          subtitle: Text(
                            [
                              for (final x in plan.pieces)
                                if (x.field == p.id)
                                  '${t(x.crop)}: ${formatArea(x.area * 100)}',
                              if (plan.idle[p.id] case final free?)
                                t('map.free_here', {
                                  'area': formatArea(free * 100),
                                }),
                            ].join('\n'),
                          ),
                        ),
                      ),
                  Text(t('planner.note'), style: theme.textTheme.bodySmall),
                  gap,
                  if (farm.can('crop') && plan.pieces.isNotEmpty)
                    if (_sown case final sown when sown.isNotEmpty)
                      Text(
                        t('planner.sown', {
                          'season': _season,
                          'numbers': sown.join(', '),
                        }),
                      )
                    else
                      FilledButton.icon(
                        icon: const Icon(Icons.check),
                        label: Text(t('planner.save', {'season': _season})),
                        onPressed: _save,
                      ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlannerPainter extends CustomPainter {
  const _PlannerPainter(this.view, this.parcels, this.pieces);

  final MapView view;

  /// Number, outline and the edge of the way in.
  final List<(String, Rings, List<GeoPoint>)> parcels;
  final List<PlanPiece> pieces;

  @override
  void paint(Canvas canvas, Size size) {
    Offset on(GeoPoint p) {
      final (x, y) = view.toCanvas(p);
      return Offset(x, y);
    }

    Path pathOf(Rings rings) {
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final ring in rings) {
        path.addPolygon([for (final p in ring) on(p)], true);
      }
      return path;
    }

    void label(String text, Offset middle) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            shadows: [Shadow(blurRadius: 3)],
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      painter
        ..paint(canvas, middle - Offset(painter.width / 2, painter.height / 2))
        ..dispose();
    }

    for (final piece in pieces) {
      canvas.drawPath(
        pathOf(piece.shape),
        Paint()..color = rotationColor(piece.crop),
      );
    }
    for (final (_, rings, _) in parcels) {
      canvas.drawPath(
        pathOf(rings),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white,
      );
    }
    for (final (_, _, access) in parcels) {
      if (access.length == 2) {
        canvas.drawLine(
          on(access[0]),
          on(access[1]),
          Paint()
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xFFE53935),
        );
      }
    }
    for (final piece in pieces) {
      final box = pathOf(piece.shape).getBounds();
      if (box.width > 40 && box.height > 26) {
        label(
          '${t(piece.crop)}\n${formatArea(piece.area * 100)}',
          on(pointWithin(piece.shape)),
        );
      }
    }
    for (final (number, rings, _) in parcels) {
      label(number, on(pointWithin(rings, down: 0.04)));
    }
  }

  @override
  bool shouldRepaint(_PlannerPainter old) => true;
}
