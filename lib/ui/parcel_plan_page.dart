part of 'rotation_page.dart';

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

  PlanField get _field => PlanField(
    id: parcel.id,
    area: parcel.usable,
    ground: parseOutline(
      parcel.eligible.isEmpty ? parcel.outline : parcel.eligible,
    ),
    classes: [for (final s in readClassMap(parcel.classMap)) (s.name, s.rings)],
  );

  LaidParcel? get _laid {
    if (parcel.outline.isEmpty) return null;
    return ParcelLayout(_field)
        .lay([for (final (i, a) in _areas.indexed) (_rows[i].key, a)]);
  }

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
    _change(() {
      for (final e in sizes.entries) {
        _rows[e.key].area.text = formatHectares(e.value);
      }
    });
  }

  /// The steepest slope measured on this parcel, in percent.
  num? get _steepest {
    final saved = farm.store.local('slope_${parcel.id}');
    return saved.isEmpty ? null : (jsonDecode(saved) as Map)['max'] as num?;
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
    final metres = laid?.beltWidth(i);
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
      if (rate != null) t('planner.seed', {'kg': (rate * area / 100).round()}),
      if (need != null)
        t('rotation.npk', {
          'n': need.$1.round(),
          'p': need.$2.round(),
          'k': need.$3.round(),
        }),
    ].join(' · ');
  }

  /// What the rotation and the ground say about a crop here; nothing is
  /// changed by it.
  List<String> _hints(String key, PlanPiece? piece) {
    final season = widget.season;
    final advice =
        proposals(
          season: season,
          history: _historyOf(farm, parcel.id),
          wanted: [key],
          soil: _soilOf(farm, parcel.id),
          breaks: breaksFor(_breaksOn(farm), _diseasesOn(farm, parcel.id)),
          acid: _acid(farm, parcel.id),
        ).firstOrNull?.advice ??
        const [];
    final herbicides = {
      for (final x in farm.treatments)
        if (x.date.year == season - 1 &&
            farm.crops.any((c) => c.id == x.cropId && c.areaOn(parcel.id) > 0))
          for (final product in x.products)
            if (register
                    .byName(product.name)
                    ?.type
                    .toLowerCase()
                    .contains('herbicyd') ??
                false)
              product.name,
    };
    return [
      if (farm.bannedOn(parcel.id).contains(key)) t('rotation.hint.banned'),
      for (final a in advice) t('rotation.advice.${a.name}'),
      // only where the classes of the ground are known
      if (piece != null &&
          parcel.classMap.isNotEmpty &&
          soilNeed(key) - piece.soil >= 1.5)
        t('rotation.hint.ground'),
      if (herbicides.isNotEmpty)
        t('rotation.hint.herbicide', {'list': herbicides.join(', ')}),
      if (_steepest case final max? when max >= 10)
        t('outside.slope_hint', {'max': max.round()}),
    ];
  }

  /// Puts the rows into the crops of the season. A crop with works, sprays or
  /// fertiliser on it is never removed.
  void _save() {
    final season = widget.season, id = parcel.id;
    final wanted = <String, Ares>{};
    for (final (i, a) in _areas.indexed) {
      wanted[_rows[i].key] = a;
    }
    final shapes = {
      for (final p in _laid?.pieces ?? const <PlanPiece>[]) p.crop: p.shape,
    };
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
      appBar: AppBar(
        title: Text(
          '${t('parcel.title', {'number': parcel.number})} · ${widget.season}',
        ),
      ),
      body: Column(
        children: [
          if (laid != null)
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
                    laid.pieces,
                    [for (final b in laid.borders) b.at],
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
                                  onChanged: (_) => _change(() {}),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close),
                                tooltip: t('planner.remove'),
                                onPressed: () =>
                                    _change(() => _rows.removeAt(i)),
                              ),
                            ],
                          ),
                          if (_numbers(i, row.key, laid) case final line
                              when line.isNotEmpty)
                            Text(line, style: theme.textTheme.bodySmall),
                          if (_hints(
                                row.key,
                                laid?.pieces
                                    .where((p) => p.crop == row.key)
                                    .firstOrNull,
                              )
                              case final hints)
                            Text(
                              hints.isEmpty
                                  ? t('rotation.hint.good')
                                  : hints.join(' · '),
                              style: theme.textTheme.bodySmall,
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
  const _PlannerPainter(this.view, this.parcels, this.pieces, this.handles);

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
