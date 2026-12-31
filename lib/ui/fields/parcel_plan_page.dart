part of '../rotation/rotation_page.dart';

/// The crops of one parcel in one season, set by hand: the farmer chooses
/// them and their hectares, drags the borders on the map and reads what the
/// rotation has to say. Nothing is chosen for him.
class ParcelPlanPage extends StatefulWidget {
  const ParcelPlanPage({
    super.key,
    required this.farm,
    required this.parcel,
    required this.season,
  });

  final Farm farm;
  final String parcel;
  final int season;

  @override
  State<ParcelPlanPage> createState() => _ParcelPlanState();
}

typedef _Row = ({String key, TextEditingController area});

class _ParcelPlanState extends State<ParcelPlanPage> {
  late final _rows = <_Row>[
    for (final e in _cropAreas(farm, widget.parcel, widget.season).entries)
      (key: e.key, area: TextEditingController(text: formatHectares(e.value))),
  ];
  var _changed = false;
  Divide? _held;

  /// The crops marked on the map by hand, by the field of their row. The
  /// others lie in belts on the ground left over.
  final _drawn = <TextEditingController, Rings>{};

  Rings get _ground =>
      parseOutline(parcel.eligible.isEmpty ? parcel.outline : parcel.eligible);

  @override
  void initState() {
    super.initState();
    if (parcel.outline.isEmpty) return;
    final border = parseOutline(parcel.outline);
    for (final r in _rows) {
      // an outline drawn before is kept as it is
      final shapes = [
        for (final c in farm.crops)
          if (c.season == widget.season &&
              c.kind == CropKind.main &&
              c.areaOn(widget.parcel) > 0 &&
              c.shape.isNotEmpty &&
              cropKey(c.name) == r.key)
            ...parseOutline(c.shape),
      ];
      if (shapes.isEmpty) continue;
      final here = without(shapes, without(shapes, border));
      if (here.isNotEmpty) _drawn[r.area] = here;
    }
  }

  /// The rows laid in belts: their places among all rows.
  List<int> get _belts => [
    for (var i = 0; i < _rows.length; i++)
      if (!_drawn.containsKey(_rows[i].area)) i,
  ];

  /// A crop of the plan as the marking screen takes it.
  Crop _draft(String key, Ares area, Rings? shape) => Crop(
    id: 'plan-$key',
    name: _nameOf(key),
    season: widget.season,
    shape: shape == null ? '' : outlineText(shape),
    parts: [CropPart(widget.parcel, area)],
  );

  /// Marks the crop of the row [i] on the same screen as a single crop.
  Future<void> _mark(int i) async {
    final row = _rows[i];
    final draft = _draft(row.key, parcel.usable, null);
    final picked = await Navigator.push<(List<CropPart>, String)>(
      context,
      MaterialPageRoute(
        builder: (_) => CropShapePage(
          farm: farm,
          cropId: draft.id,
          draft: draft,
          around: [
            for (final (j, other) in _rows.indexed)
              if (j != i)
                if (_drawn[other.area] case final rings?)
                  _draft(other.key, _areas[j], rings),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final border = parseOutline(parcel.outline);
    final marked = parseOutline(picked.$2);
    final here = without(marked, without(marked, border));
    final area = picked.$1
        .where((p) => p.parcelId == widget.parcel)
        .fold<Ares>(0, (sum, p) => sum + p.area);
    if (here.isEmpty || area <= 0) return;
    _change(() {
      // the newest marking wins: the others give up what it covers
      for (final (j, other) in _rows.indexed) {
        final rings = _drawn[other.area];
        if (j == i || rings == null) continue;
        if (areaOf(rings, here) < 100) continue;
        final rest = without(rings, here);
        if (rest.isEmpty) {
          _drawn.remove(other.area);
          other.area.text = '';
        } else {
          _drawn[other.area] = rest;
          other.area.text = formatHectares((areaOf(rest) / 100).round());
        }
      }
      _drawn[row.area] = here;
      row.area.text = formatHectares(area);
    });
  }

  Farm get farm => widget.farm;
  Parcel get parcel => farm.parcels.firstWhere((p) => p.id == widget.parcel);

  @override
  void dispose() {
    for (final r in _rows) {
      r.area.dispose();
    }
    super.dispose();
  }

  List<Ares> get _areas => [
    for (final r in _rows) parseHectares(r.area.text) ?? 0,
  ];

  PlanField get _field {
    var ground = _ground;
    var area = parcel.usable;
    final areas = _areas;
    for (final (i, r) in _rows.indexed) {
      if (_drawn[r.area] case final rings?) {
        ground = without(ground, rings);
        area -= areas[i];
      }
    }
    return PlanField(
      id: parcel.id,
      area: area < 0 ? 0 : area,
      ground: ground,
      classes: [
        for (final s in readClassMap(parcel.classMap)) (s.name, s.rings),
      ],
    );
  }

  LaidParcel? get _laid {
    if (parcel.outline.isEmpty) return null;
    final areas = _areas;
    final field = _field;
    // marked whole: no ground is left for belts
    if (field.ground.every((r) => r.isEmpty)) return null;
    return ParcelLayout(field)
        .lay([for (final i in _belts) (_rows[i].key, areas[i])]);
  }

  /// Every crop on the map: the marked ones and the belts.
  List<PlanPiece> _pieces(LaidParcel? laid) => [
    for (final (i, r) in _rows.indexed)
      if (_drawn[r.area] case final rings?)
        PlanPiece(widget.parcel, r.key, _areas[i], rings, _soilUnder(rings)),
    ...?laid?.pieces,
  ];

  /// The mean value of the classes under a shape, the middle one without them.
  double _soilUnder(Rings shape) {
    var sum = 0.0, weight = 0.0;
    for (final (name, rings) in _field.classes) {
      final m = areaOf(shape, rings);
      sum += m * soilValue(name);
      weight += m;
    }
    return weight > 0 ? sum / weight : 3;
  }

  /// The pieces of the weakest classes: room for fallow or a flower strip.
  List<(String, Ares)> get _weakest => [
    for (final s in readClassMap(parcel.classMap))
      if (soilValue(s.name) <= 1)
        if ((areaOf(s.rings) / 100).round() case final ares when ares >= 5)
          (s.name, ares),
  ];

  void _change(VoidCallback change) => setState(() {
    change();
    _changed = true;
  });

  void _add(String key) {
    final left = parcel.usable - _areas.fold<Ares>(0, (a, b) => a + b);
    _change(
      () => _rows.add((
        key: key,
        area: TextEditingController(text: left > 0 ? formatHectares(left) : ''),
      )),
    );
  }

  /// A finger put on a handle holds that border.
  bool _grab(Offset at, MapView view) {
    for (final border in _laid?.borders ?? const <Divide>[]) {
      final (x, y) = view.toCanvas(border.at);
      if ((at - Offset(x, y)).distance < 32) {
        _held = border;
        return true;
      }
    }
    return false;
  }

  void _drag(Offset at, MapView view) {
    final held = _held, laid = _laid;
    if (held == null || laid == null) return;
    final sizes = laid.drag(
      held,
      view.fromCanvas(at.dx, at.dy),
      step: farm.seederWidth,
    );
    if (sizes.isEmpty) return;
    // the borders count the belts only
    final belts = _belts;
    _change(() {
      for (final e in sizes.entries) {
        _rows[belts[e.key]].area.text = formatHectares(e.value);
      }
    });
  }

  /// Width, passes, seed and nutrients of the crop in the row [i].
  String _numbers(int i, String key, LaidParcel? laid) {
    final area = _areas[i];
    if (area <= 0) return '';
    final rule = farm.rotationRule('crop:$key');
    final rate = (rule['seed'] as num?)?.toDouble() ?? seedRates[key];
    final y = rule['yield'] as num?;
    final need = y == null
        ? null
        : needs(key, area, y.toDouble(), _soilOf(farm, parcel.id));
    final belt = _belts.indexOf(i);
    final metres = belt < 0 ? null : laid?.beltWidth(belt);
    String passes(double wide) =>
        (metres! / wide).toStringAsFixed(1).replaceAll('.', ',');
    return [
      if (metres != null) t('planner.wide', {'metres': metres.round()}),
      if (metres != null)
        if (farm.seederWidth case final w? when w > 0)
          t('planner.passes.seeder', {'count': passes(w)}),
      if (metres != null)
        if (farm.sprayerWidth case final w? when w > 0)
          t('planner.passes.sprayer', {'count': passes(w)}),
      if (metres != null && _combined(key))
        if (farm.headerWidth case final w? when w > 0)
          t('planner.passes.header', {'count': passes(w)}),
      if (rate != null) t('planner.seed', {'kg': (rate * area / 100).round()}),
      if (need != null)
        t('rotation.npk', {
          'n': need.$1.round(),
          'p': need.$2.round(),
          'k': need.$3.round(),
        }),
    ].join(' · ');
  }

  /// Puts the rows into the crops of the season. A crop with works, sprays or
  /// fertiliser on it is never removed.
  void _save() {
    final season = widget.season, id = parcel.id;
    final wanted = <String, Ares>{};
    for (final (i, a) in _areas.indexed) {
      wanted[_rows[i].key] = a;
    }
    final shapes = {for (final p in _pieces(_laid)) p.crop: p.shape};
    final mine = [
      for (final c in farm.crops)
        if (c.season == season && c.kind == CropKind.main && c.areaOn(id) > 0)
          c,
    ];
    final held = {
      for (final c in mine)
        if (!wanted.containsKey(cropKey(c.name)) && !farm.canDeleteCrop(c))
          c.name,
    };
    if (held.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('rotation.hint.kept', {'list': held.join(', ')})),
        ),
      );
      return;
    }
    final ground = parseOutline(parcel.outline);
    final done = <String>{};
    for (final c in mine) {
      final key = cropKey(c.name);
      final area = done.add(key) ? wanted[key] : null;
      final others = [
        for (final p in c.parts)
          if (p.parcelId != id) p,
      ];
      if (area == null && others.isEmpty) {
        farm.deleteCrop(c);
        continue;
      }
      // the outline of a crop lying on other parcels too keeps their ground
      var shape = c.shape;
      if (others.isEmpty) {
        shape = shapes[key] == null ? '' : outlineText(shapes[key]!);
      } else if (c.shape.isNotEmpty) {
        shape = outlineText([
          ...without(parseOutline(c.shape), ground),
          ...?shapes[key],
        ]);
      }
      farm.saveCrop(
        Crop.fromJson(c.id, {
          ...c.toJson(),
          'parts': [
            for (final p in [...others, if (area != null) CropPart(id, area)])
              {'parcel_id': p.parcelId, 'area': p.area},
          ],
          'shape': shape,
        }),
      );
    }
    for (final e in wanted.entries) {
      if (done.contains(e.key)) continue;
      farm.saveCrop(
        Crop(
          id: Store.newId(),
          name: _nameOf(e.key),
          season: season,
          eppo: cropCatalog[e.key] ?? '',
          shape: shapes[e.key] == null ? '' : outlineText(shapes[e.key]!),
          parts: [CropPart(id, e.value)],
        ),
      );
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final laid = _laid;
    final pieces = _pieces(laid);
    final areas = _areas;
    final left = parcel.usable - areas.fold<Ares>(0, (a, b) => a + b);
    final used = {for (final r in _rows) r.key};
    final ok =
        left >= 0 && areas.every((a) => a > 0) && used.length == _rows.length;
    final suggested = [
      for (final p in proposals(
        season: widget.season,
        history: _historyOf(farm, parcel.id),
        wanted: _wantedOn(farm),
        soil: _soilOf(farm, parcel.id),
        breaks: breaksFor(_breaksOn(farm), _diseasesOn(farm, parcel.id)),
        acid: _acid(farm, parcel.id),
      ))
        if (p.score >= 0 &&
            !used.contains(p.key) &&
            !farm.bannedOn(parcel.id).contains(p.key))
          p.key,
    ].take(3);
    final before = _cropsIn(farm, parcel.id, widget.season - 1);
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(
          '${t('parcel.title', {'number': parcel.number})} · ${widget.season}',
        ),
      ),
      body: Column(
        children: [
          if (parcel.outline.isNotEmpty)
            SizedBox(
              height: 340,
              child: ZoomMap(
                ortho: false,
                fit: parseOutline(parcel.outline).expand((r) => r).toList(),
                onDragStart: _grab,
                onDrag: _drag,
                overlay: (view) => CustomPaint(
                  painter: _PlannerPainter(
                    view,
                    [(parcel.number, parseOutline(parcel.outline))],
                    pieces,
                    [for (final b in laid?.borders ?? const <Divide>[]) b.at],
                    [
                      for (final s in farm.spots)
                        if (s.parcelId == parcel.id && s.lat != null)
                          (
                            (lat: s.lat!, lon: s.lon!),
                            t('spot.kind.${s.kind}'),
                          ),
                    ],
                  ),
                ),
              ),
            ),
          Expanded(
            child: PageBody(
              children: [
                Text(
                  [
                    t('planner.usable', {
                      'area': formatHectares(parcel.usable),
                    }),
                    if (before.isNotEmpty)
                      t('rotation.after', {
                        'crop': before.map(_nameOf).join(' + '),
                      }),
                  ].join(' · '),
                ),
                for (final (i, row) in _rows.indexed)
                  Card(
                    key: ObjectKey(row.area),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.square, color: rotationColor(row.key)),
                              const SizedBox(width: 8),
                              Expanded(child: Text(_nameOf(row.key))),
                              SizedBox(
                                width: 96,
                                child: TextField(
                                  controller: row.area,
                                  keyboardType: decimalKeyboard,
                                  inputFormatters: decimalInput,
                                  decoration: const InputDecoration(
                                    suffixText: 'ha',
                                  ),
                                  // a typed number lays the crop in a belt
                                  onChanged: (_) =>
                                      _change(() => _drawn.remove(row.area)),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close),
                                tooltip: t('planner.remove'),
                                onPressed: () => _change(() {
                                  _drawn.remove(row.area);
                                  _rows.removeAt(i);
                                }),
                              ),
                            ],
                          ),
                          if (parcel.outline.isNotEmpty)
                            Wrap(
                              spacing: 8,
                              children: [
                                TextButton.icon(
                                  icon: const Icon(Icons.draw_outlined),
                                  label: Text(t('planner.mark')),
                                  onPressed: () => _mark(i),
                                ),
                                if (_drawn.containsKey(row.area))
                                  TextButton(
                                    onPressed: () =>
                                        _change(() => _drawn.remove(row.area)),
                                    child: Text(t('planner.belt')),
                                  ),
                              ],
                            ),
                          if (_numbers(i, row.key, laid) case final line
                              when line.isNotEmpty)
                            Text(line, style: theme.textTheme.bodySmall),
                          CropHints(
                            farm: farm,
                            parcel: parcel,
                            crop: row.key,
                            season: widget.season,
                            piece: pieces
                                .where((p) => p.crop == row.key)
                                .firstOrNull,
                          ),
                        ],
                      ),
                    ),
                  ),
                Text(
                  t(left < 0 ? 'rotation.split.over' : 'rotation.split.left', {
                    'area': formatHectares(left.abs()),
                  }),
                  style: TextStyle(
                    color: left < 0 ? theme.colorScheme.error : null,
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: _add,
                  itemBuilder: (_) => [
                    for (final key in cropCatalog.keys)
                      if (!used.contains(key) &&
                          groupOf(key) != CropGroup.fruit)
                        PopupMenuItem(value: key, child: Text(t(key))),
                  ],
                  child: ListTile(
                    leading: const Icon(Icons.add),
                    title: Text(t('planner.add')),
                  ),
                ),
                if (suggested.isNotEmpty) ...[
                  Text(t('rotation.hint.fits')),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final key in suggested)
                        ActionChip(
                          label: Text(t(key)),
                          onPressed: () => _add(key),
                        ),
                    ],
                  ),
                ],
                for (final (name, area) in _weakest)
                  Text(
                    t('organise.weak', {
                      'class': name,
                      'area': formatHectares(area),
                    }),
                    style: theme.textTheme.bodySmall,
                  ),
                if (laid != null)
                  Text(t('planner.note'), style: theme.textTheme.bodySmall),
                gap,
                if (farm.can('crop'))
                  FilledButton.icon(
                    icon: const Icon(Icons.check),
                    label: Text(t('planner.save', {'season': widget.season})),
                    onPressed: _changed && ok ? _save : null,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlannerPainter extends CustomPainter {
  const _PlannerPainter(
    this.view,
    this.parcels,
    this.pieces,
    this.handles,
    this.spots,
  );

  /// Places noted in the field.
  final List<(GeoPoint, String)> spots;

  final MapView view;

  /// Number and outline.
  final List<(String, Rings)> parcels;
  final List<PlanPiece> pieces;

  /// Where the borders can be taken hold of.
  final List<GeoPoint> handles;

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
    for (final (_, rings) in parcels) {
      canvas.drawPath(
        pathOf(rings),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white,
      );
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
    for (final (at, name) in spots) {
      canvas.drawCircle(on(at), 5, Paint()..color = Colors.amber);
      label(name, on(at).translate(0, 14));
    }
    for (final at in handles) {
      final middle = on(at);
      canvas
        ..drawCircle(middle, 13, Paint()..color = Colors.white)
        ..drawCircle(
          middle,
          13,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.black,
        );
      final arrows = Paint()
        ..strokeWidth = 2
        ..color = Colors.black;
      canvas.drawLine(middle.translate(-7, 0), middle.translate(7, 0), arrows);
      for (final side in [-1.0, 1.0]) {
        final tip = middle.translate(7 * side, 0);
        canvas
          ..drawLine(tip, tip.translate(-3 * side, -3), arrows)
          ..drawLine(tip, tip.translate(-3 * side, 3), arrows);
      }
    }
    for (final (number, rings) in parcels) {
      label(number, on(pointWithin(rings, down: 0.04)));
    }
  }

  @override
  bool shouldRepaint(_PlannerPainter old) => true;
}
