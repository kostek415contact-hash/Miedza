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

  /// The plans to choose from and which of them is shown.
  var _variants = <(PlanStyle, FieldPlan)>[];
  var _chosen = 0;
  FieldPlan? get _plan => _variants.elementAtOrNull(_chosen)?.$2;

  /// Crop key to the parcel it has to go to.
  late final Map<String, String> _pinned = _readPins();
  var _marking = false;
  var _along = true;

  /// The first end of a way in, waiting for the second.
  (String, GeoPoint)? _first;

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

  Map<String, String> _readPins() {
    try {
      final text = farm.store.local('plan_pins');
      if (text.isNotEmpty) {
        return Map<String, String>.from(jsonDecode(text) as Map);
      }
    } on Object {
      // written by another version
    }
    return {};
  }

  void _pin(String crop, String parcel) {
    setState(() {
      parcel.isEmpty ? _pinned.remove(crop) : _pinned[crop] = parcel;
      _variants = [];
    });
    farm.store.setLocal('plan_pins', jsonEncode(_pinned));
  }

  /// How a parcel was shared in the last season before the planned one which
  /// says anything, and all which grew on it.
  (List<double>, Set<String>) _past(Parcel p) {
    final seasons = <int, List<Crop>>{};
    for (final c in farm.crops) {
      if (c.season < _season && c.kind == CropKind.main && c.areaOn(p.id) > 0) {
        (seasons[c.season] ??= []).add(c);
      }
    }
    if (seasons.isEmpty || p.usable == 0) return (const [], const {});
    final last = seasons[seasons.keys.reduce((a, b) => a > b ? a : b)]!;
    return (
      [
        for (final c in last)
          if (c.areaOn(p.id) * 20 >= p.usable) c.areaOn(p.id) / p.usable,
      ],
      {
        for (final list in seasons.values)
          for (final c in list) cropKey(c.name),
      },
    );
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
        shares: _past(p).$1,
        grown: _past(p).$2,
        area: p.usable,
        ground: parseOutline(p.eligible.isEmpty ? p.outline : p.eligible),
        classes: [for (final s in readClassMap(p.classMap)) (s.name, s.rings)],
        history: _historyOf(farm, p.id),
        soil: _soilOf(farm, p.id),
        breaks: breaksFor(_breaksOn(farm), _diseasesOn(farm, p.id)),
        acid: _acid(farm, p.id),
        banned: farm.rotationFields[p.id]?.banned ?? const {},
        // left out by the farmer, or a lease which ends before the season
        fixed:
            (farm.rotationFields[p.id]?.fixed ?? false) ||
            ((_parcelRule(farm, p.id)['until'] as int?) ?? _season) < _season,
        set: farm.rotationPins[_season]?[p.id],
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

  /// The hectares of every crop as the crop rotation proposes them.
  void _fromRotation() {
    final picked = _planOf(farm, Variant.habit)[_season] ?? const [];
    final areas = <String, Ares>{};
    for (final f in picked) {
      // the share of the parcel which can be farmed
      final part = f.parcel.area == 0
          ? 0
          : (f.area * f.parcel.usable / f.parcel.area).round();
      areas[f.key] = (areas[f.key] ?? 0) + part;
    }
    if (areas.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('planner.no_rotation'))));
      return;
    }
    setState(() {
      _wanted
        ..clear()
        ..addAll({
          for (final e in areas.entries)
            e.key: TextEditingController(text: formatHectares(e.value)),
        });
      _variants = [];
    });
  }

  /// What the rotation has to say about a piece.
  List<Advice> _remarks(PlanField field, String crop) =>
      proposals(
        season: _season,
        history: field.history,
        wanted: [crop],
        soil: field.soil,
        breaks: field.breaks,
        acid: field.acid,
      ).firstOrNull?.advice ??
      const [];

  void _lay() {
    final wanted = <String, Ares>{};
    for (final e in _wanted.entries) {
      final area = parseHectares(e.value.text);
      if (area != null && area > 0) wanted[e.key] = area;
    }
    final fields = _fields;
    final seen = <String>{};
    final variants = <(PlanStyle, FieldPlan)>[];
    for (final style in PlanStyle.values) {
      final plan = planFields(
        season: _season,
        fields: fields,
        wanted: wanted,
        least: parseHectares(_least.text) ?? 30,
        along: _along,
        style: style,
        pinned: _pinned,
      );
      // the same plan twice is no choice
      final same = [
        for (final p in plan.pieces) '${p.field} ${p.crop} ${p.area}',
      ]..sort();
      if (seen.add(same.join(';'))) variants.add((style, plan));
    }
    setState(() {
      _variants = variants;
      _chosen = 0;
    });
  }

  /// The point of an outline nearest to a tap, within reach of a finger.
  (Parcel, GeoPoint)? _nearest(Offset at, MapView view, Iterable<Parcel> of) {
    (Parcel, GeoPoint)? best;
    var near = 30.0;
    for (final p in of) {
      for (final ring in parseOutline(p.outline)) {
        for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
          final (ax, ay) = view.toCanvas(ring[j]);
          final (bx, by) = view.toCanvas(ring[i]);
          final a = Offset(ax, ay), d = Offset(bx - ax, by - ay);
          if (d.distanceSquared == 0) continue;
          final share =
              (((at - a).dx * d.dx + (at - a).dy * d.dy) / d.distanceSquared)
                  .clamp(0.0, 1.0);
          final off = (at - a - d * share).distance;
          if (off < near) {
            near = off;
            best = (
              p,
              (
                lat: ring[j].lat + (ring[i].lat - ring[j].lat) * share,
                lon: ring[j].lon + (ring[i].lon - ring[j].lon) * share,
              ),
            );
          }
        }
      }
    }
    return best;
  }

  void _setAccess(Parcel parcel, String access) {
    farm.saveParcel(
      Parcel.fromJson(parcel.id, {...parcel.toJson(), 'access': access}),
    );
    setState(() {
      _first = null;
      _variants = [];
    });
  }

  /// The first tap puts one end of the way in, the second, on the same parcel,
  /// the other.
  void _mark(Offset at, MapView view) {
    final first = _first;
    final hit = _nearest(at, view, [
      for (final p in _drawn)
        if (first == null || p.id == first.$1) p,
    ]);
    if (hit == null) return;
    final (parcel, point) = hit;
    if (first == null) {
      setState(() => _first = (parcel.id, point));
    } else {
      final a = first.$2;
      _setAccess(parcel, '${a.lon} ${a.lat},${point.lon} ${point.lat}');
    }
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
                      (
                        p.number,
                        parseOutline(p.outline),
                        p.id == _first?.$1 ? [_first!.$2] : _accessOf(p),
                      ),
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
                    subtitle: Text(
                      t(
                        _first == null
                            ? 'planner.access_note'
                            : 'planner.access_second',
                      ),
                    ),
                    value: _marking,
                    onChanged: (v) => setState(() {
                      _marking = v;
                      _first = null;
                    }),
                  ),
                if (_marking)
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final p in parcels)
                        if (p.access.isNotEmpty)
                          InputChip(
                            label: Text(
                              t('planner.access_of', {'number': p.number}),
                            ),
                            onDeleted: () => _setAccess(p, ''),
                          ),
                    ],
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
                    _variants = [];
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
                        Expanded(
                          child: Text(
                            numbers[_pinned[key]] == null
                                ? t(key)
                                : '${t(key)} → ${numbers[_pinned[key]]}',
                          ),
                        ),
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
                        PopupMenuButton<String>(
                          icon: Icon(
                            _pinned[key] == null
                                ? Icons.push_pin_outlined
                                : Icons.push_pin,
                          ),
                          tooltip: t('planner.pin'),
                          onSelected: (id) => _pin(key, id),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: '',
                              child: Text(t('planner.pin_none')),
                            ),
                            for (final p in parcels)
                              PopupMenuItem(
                                value: p.id,
                                child: Text(
                                  t('parcel.title', {'number': p.number}),
                                ),
                              ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: t('planner.remove'),
                          onPressed: () => setState(() {
                            _wanted.remove(key);
                            _variants = [];
                          }),
                        ),
                      ],
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: _fromRotation,
                  icon: const Icon(Icons.autorenew),
                  label: Text(t('planner.from_rotation')),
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
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: true, label: Text(t('planner.along'))),
                    ButtonSegment(
                      value: false,
                      label: Text(t('planner.across')),
                    ),
                  ],
                  selected: {_along},
                  onSelectionChanged: (v) {
                    _along = v.first;
                    if (_variants.isEmpty) {
                      setState(() {});
                    } else {
                      _lay();
                    }
                  },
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
                  if (_variants.length > 1)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < _variants.length; i++)
                          ChoiceChip(
                            label: Text(
                              t('planner.style.${_variants[i].$1.name}'),
                            ),
                            selected: i == _chosen,
                            onSelected: (_) => setState(() => _chosen = i),
                          ),
                      ],
                    ),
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
                              for (final x in plan.pieces)
                                if (x.field == p.id)
                                  for (final a in _remarks(
                                    _fields.firstWhere((f) => f.id == p.id),
                                    x.crop,
                                  ))
                                    '${t(x.crop)}: '
                                        '${t('rotation.advice.${a.name}')}',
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
    final red = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFE53935);
    for (final (_, rings, access) in parcels) {
      if (access.length == 1) {
        canvas.drawCircle(on(access[0]), 6, red..style = PaintingStyle.fill);
        red.style = PaintingStyle.stroke;
      } else if (access.length == 2) {
        canvas.drawPath(_along(rings, on, on(access[0]), on(access[1])), red);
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

  /// The shorter way along the outline from one point of it to another.
  static Path _along(
    Rings rings,
    Offset Function(GeoPoint) on,
    Offset from,
    Offset to,
  ) {
    var best = Path()
      ..moveTo(from.dx, from.dy)
      ..lineTo(to.dx, to.dy);
    var near = double.infinity;
    for (final ring in rings) {
      final path = Path()..addPolygon([for (final p in ring) on(p)], true);
      for (final metric in path.computeMetrics()) {
        (double, double) find(Offset at) {
          var found = 0.0, off = double.infinity;
          for (var d = 0.0; d <= metric.length; d += 1) {
            final here = metric.getTangentForOffset(d)?.position;
            if (here != null && (here - at).distance < off) {
              off = (here - at).distance;
              found = d;
            }
          }
          return (found, off);
        }

        final (a, offA) = find(from);
        final (b, offB) = find(to);
        if (offA + offB >= near) continue;
        near = offA + offB;
        final low = a < b ? a : b, high = a < b ? b : a;
        if (high - low <= metric.length / 2) {
          best = metric.extractPath(low, high);
        } else {
          best = metric.extractPath(high, metric.length)
            ..addPath(metric.extractPath(0, low), Offset.zero);
        }
        if (high - low < 1) {
          best = Path()..addOval(Rect.fromCircle(center: from, radius: 2));
        }
      }
    }
    return best;
  }

  @override
  bool shouldRepaint(_PlannerPainter old) => true;
}
