import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/crop_shapes.dart';
import '../data/farm.dart';
import '../domain/autofill.dart';
import '../domain/crop_catalog.dart';
import '../domain/cut.dart';
import '../domain/geo.dart';
import '../domain/models.dart';
import '../domain/scale_to.dart';
import '../domain/shapes.dart';
import '../l10n/strings.dart';
import 'cut_page.dart';
import 'make_room.dart';
import 'rotation_page.dart' show CropHints, cropKey;
import 'stage.dart';
import 'widgets.dart';
import 'zoom_map.dart';

enum _Mode { view, split, merge, draw }

/// A crop on the map: splitting it with a line, merging it with a touching
/// one, or drawing where it lies.
class CropShapePage extends StatefulWidget {
  const CropShapePage({
    super.key,
    required this.farm,
    required this.cropId,
    this.draft,
    this.around,
  });

  final Farm farm;
  final String cropId;

  /// A crop still in the form: it is only drawn, and the page returns its
  /// parts and outline instead of saving them.
  final Crop? draft;

  /// The other crops of the season as planned, in place of the saved ones.
  final List<Crop>? around;

  @override
  State<CropShapePage> createState() => _ShapeState();
}

class _ShapeState extends State<CropShapePage> {
  late var _mode = widget.draft == null ? _Mode.view : _Mode.draw;
  final _points = <GeoPoint>[];
  int? _held;

  /// Whether a drawing is pulled to the borders around it.
  var _snap = true;

  /// How the area is marked: point by point, or by two corners.
  var _rectangle = false;

  Farm get farm => widget.farm;

  List<Crop> get _others => widget.around ?? farm.crops;

  Crop? get _crop =>
      widget.draft ??
      farm.crops.where((c) => c.id == widget.cropId).firstOrNull;

  /// Crops which may be merged with this one.
  List<Crop> _neighbours(Crop crop, Rings shape) => [
    for (final c in farm.crops)
      if (c.id != crop.id &&
          c.season == crop.season &&
          c.kind == crop.kind &&
          !c.ended)
        if (farm.geometryOf(c) case final other? when touching(shape, other)) c,
  ];

  /// The borders a drawing is pulled to: of the parcels and the other crops.
  List<Rings> _borders(Crop crop) => [
    for (final p in farm.parcels)
      if (p.outline.isNotEmpty) parseOutline(p.outline),
    for (final c in _others)
      if (c.season == crop.season && !c.ended && c.id != crop.id)
        ?farm.geometryOf(c),
  ];

  /// The point under the finger, on a border when one is close on the screen.
  GeoPoint _placed(Offset at, MapView view, List<Rings> borders) {
    final p = view.fromCanvas(at.dx, at.dy);
    // a split line has to start and end outside the field
    if (!_snap || _mode != _Mode.draw) return p;
    final (x, y) = Flat(p).toMetres(view.fromCanvas(at.dx + 30, at.dy));
    return snapToBorders(p, borders, sqrt(x * x + y * y)) ?? p;
  }

  void _switch(_Mode mode) => setState(() {
    _mode = mode;
    _rectangle = false;
    _points.clear();
  });

  /// The border of the parcel the crop is on, to mark all of it at once.
  List<GeoPoint> _wholeParcel(Crop crop) {
    for (final part in crop.parts) {
      for (final p in farm.allParcels) {
        if (p.id != part.parcelId || p.outline.isEmpty) continue;
        final ring = parseOutline(p.outline).first;
        return ring.first == ring.last
            ? ring.sublist(0, ring.length - 1)
            : ring;
      }
    }
    return const [];
  }

  /// Moves one side of the drawing until it has the area of the crop.
  void _scale(Crop crop) {
    final fitted = scaleTo(
      _points,
      [
        for (final p in farm.parcels)
          if (p.outline.isNotEmpty) parseOutline(p.outline),
      ],
      crop.area * 100.0,
      (ring) => areaOf(farm.fitted(crop, [ring]).$1),
    );
    if (fitted == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('shape.scale.failed'))));
      return;
    }
    setState(() {
      _rectangle = false;
      _points
        ..clear()
        ..addAll(fitted);
    });
  }

  /// Two tapped corners make a rectangle; a third tap starts it anew.
  void _corner(GeoPoint p) => setState(() {
    if (_points.length != 1) {
      _points
        ..clear()
        ..add(p);
      return;
    }
    final a = _points.single;
    _points.addAll([(lat: a.lat, lon: p.lon), p, (lat: p.lat, lon: a.lon)]);
  });

  Widget _chip(String key, bool selected, VoidCallback? onTap) => ChoiceChip(
    label: Text(t(key)),
    selected: selected,
    onSelected: onTap == null ? null : (_) => onTap(),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final crop = _crop;
      if (crop == null) {
        return Scaffold(
          appBar: AppBar(automaticallyImplyLeading: false),
          body: Center(child: Text(t('crop.gone'))),
          bottomNavigationBar: const FormFooter(),
        );
      }
      final theme = Theme.of(context);
      final shape = widget.draft == null ? farm.geometryOf(crop) : null;
      final grounds = [
        for (final p in farm.parcels)
          if (p.outline.isNotEmpty) (p.number, parseOutline(p.outline)),
      ];
      var around = [
        ...?shape?.expand((r) => r),
        for (final part in crop.parts)
          for (final p in farm.allParcels)
            if (p.id == part.parcelId)
              ...parseOutline(p.outline).expand((r) => r),
      ];
      // a parcel without a border: the other ones show the way
      if (around.isEmpty && widget.draft != null) {
        around = [for (final g in grounds) ...g.$2.expand((r) => r)];
      }
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(
            widget.draft == null
                ? '${crop.plotLabel} ${crop.name}'.trim()
                : t('shape.pick'),
          ),
        ),
        body: around.isEmpty
            ? PageBody(children: [Text(t('cut.no_outline'))])
            : _layout(
                context,
                _map(crop, shape, grounds, around),
                PageBody(
                  children: [
                    // a crop still in the form has no area yet
                    if (widget.draft == null)
                      Text(
                        formatArea(crop.area * 100),
                        style: theme.textTheme.titleMedium,
                      ),
                    ..._controls(context, crop, shape),
                  ],
                ),
              ),
      );
    },
  );

  /// On a wide screen the map takes the whole height, with the controls beside.
  Widget _layout(BuildContext context, Widget map, Widget controls) =>
      MediaQuery.sizeOf(context).width >= 900
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: map),
            SizedBox(width: 380, child: controls),
          ],
        )
      : Column(
          children: [
            SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.55,
              child: map,
            ),
            Expanded(child: controls),
          ],
        );

  List<Widget> _controls(BuildContext context, Crop crop, Rings? shape) {
    Widget button(String key, VoidCallback? onPressed, [bool main = false]) =>
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: main
              ? FilledButton(onPressed: onPressed, child: Text(t(key)))
              : OutlinedButton(onPressed: onPressed, child: Text(t(key))),
        );
    final undo = button(
      'shape.undo',
      _points.isEmpty ? null : () => setState(_points.removeLast),
    );
    final cancel = button('shape.cancel', () => _switch(_Mode.view));
    if (_mode == _Mode.draw) {
      final (fit, round) = _points.length < 3
          ? (const <List<GeoPoint>>[], const <(Crop, double)>[])
          : farm.fitted(crop, [_points], widget.around);
      final parts = fit.isEmpty ? const <CropPart>[] : _partsOf(fit);
      final drawn = fit.isEmpty ? 0.0 : areaOf(fit);
      final outside = drawn - parts.fold(0, (sum, p) => sum + p.area) * 100.0;
      return [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _chip('shape.chip.draw', !_rectangle, () {
              setState(() {
                _rectangle = false;
                _points.clear();
              });
            }),
            _chip(
              'shape.chip.whole',
              false,
              _wholeParcel(crop).isEmpty
                  ? null
                  : () => setState(() {
                      _rectangle = false;
                      _points
                        ..clear()
                        ..addAll(_wholeParcel(crop));
                    }),
            ),
            _chip('shape.chip.rectangle', _rectangle, () {
              setState(() {
                _rectangle = true;
                _points.clear();
              });
            }),
          ],
        ),
        gap,
        Text(
          t(
            _rectangle
                ? 'shape.rectangle.hint'
                : widget.draft == null
                ? 'shape.draw.hint'
                : 'shape.pick.hint',
          ),
        ),
        if (drawn > 0)
          Text(
            t('area.marked', {'area': formatArea(drawn)}),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        if (widget.draft == null &&
            drawn > 0 &&
            (drawn - crop.area * 100).abs() >= 50)
          FilledButton.tonalIcon(
            onPressed: () => _scale(crop),
            icon: const Icon(Icons.straighten),
            label: Text(
              t('shape.scale', {'area': formatArea(crop.area * 100)}),
            ),
          ),
        Card(
          child: SwitchListTile(
            title: Text(t('shape.snap')),
            value: _snap,
            onChanged: (v) => setState(() => _snap = v),
          ),
        ),
        // what the rotation and the ground say, while it is being marked
        if (crop.name.isNotEmpty)
          for (final p
              in parts.isNotEmpty
                  ? parts
                  : crop.parts.where((_) => widget.draft != null))
            if (farm.allParcels.where((x) => x.id == p.parcelId).firstOrNull
                case final parcel?)
              CropHints(
                farm: farm,
                parcel: parcel,
                crop: cropKey(crop.name),
                season: crop.season,
                shape: parts.length == 1 ? fit : null,
                named: parts.length > 1,
              ),
        for (final (other, m) in round)
          Text(
            t('overlap.round', {'name': other.name, 'area': formatArea(m)}),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        for (final p in parts) ...[
          Text(_part(p)),
          ?_tooMuch(context, crop, p, fit),
        ],
        // more than the rounding of the parts
        if (parts.isNotEmpty && outside > 200)
          Text(t('area.outside', {'area': formatArea(outside)})),
        button(
          widget.draft == null ? 'shape.draw.save' : 'shape.use',
          parts.isEmpty
              ? null
              : widget.draft == null
              ? () => _draw(crop, parts, fit)
              : () => Navigator.pop(context, (parts, wktOf(fit))),
          true,
        ),
        undo,
        widget.draft == null
            ? cancel
            : button('shape.cancel', () => Navigator.pop(context)),
      ];
    }
    if (shape == null) {
      return [
        Text(t('shape.unknown')),
        button('shape.draw', () => _switch(_Mode.draw), true),
      ];
    }
    final chips = Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        _chip(
          'shape.chip.line',
          _mode == _Mode.split,
          () => _switch(_Mode.split),
        ),
        _chip('shape.chip.square', false, () {
          final parcel = farm.parcels
              .where((p) => crop.areaOn(p.id) > 0)
              .firstOrNull;
          if (parcel == null) return;
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => CutPage(farm: farm, parcel: parcel),
            ),
          );
        }),
        _chip(
          'shape.chip.merge',
          _mode == _Mode.merge,
          _neighbours(crop, shape).isEmpty ? null : () => _switch(_Mode.merge),
        ),
      ],
    );
    Widget piece(String key, Rings rings, String note) => Card(
      child: ListTile(
        title: Text(
          t(key, {'area': formatArea(areaOf(rings))}),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(note),
      ),
    );
    if (_mode == _Mode.split) {
      final pieces = splitShape(shape, _points);
      return [
        chips,
        gap,
        Text(t('shape.split.hint')),
        if (pieces != null) ...[
          piece(
            'shape.part.a',
            pieces.$1,
            t('shape.part.stays', {'name': crop.name}),
          ),
          piece('shape.part.b', pieces.$2, t('shape.part.new')),
        ],
        button(
          'shape.finish',
          pieces == null ? null : () => _split(crop, pieces),
          true,
        ),
        undo,
        cancel,
      ];
    }
    if (_mode == _Mode.merge) {
      return [chips, gap, Text(t('shape.merge.hint')), cancel];
    }
    return [
      if (crop.ended)
        Text(t('shape.ended'))
      else ...[
        // drawings made before the ground was shared out
        for (final (other, m) in farm.covered(crop, shape))
          Card(
            child: ListTile(
              leading: Icon(
                Icons.warning_amber,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                t('overlap.with', {'name': other.name, 'area': formatArea(m)}),
              ),
              subtitle: Text(t('overlap.fix')),
              onTap: farm.can('crop') ? () => _fix(crop, other) : null,
            ),
          ),
        chips,
        if (_neighbours(crop, shape).isEmpty) Text(t('shape.merge.none')),
        button('shape.redraw', () => _switch(_Mode.draw)),
      ],
    ];
  }

  /// Said when the drawing and the other crops need more than the parcel has.
  Widget? _tooMuch(BuildContext context, Crop crop, CropPart part, Rings fit) {
    final parcel = farm.allParcels.firstWhere((x) => x.id == part.parcelId);
    final used = peakUsage(parcel.id, [
      for (final c in farm.crops)
        if (c.id != crop.id && c.season == crop.season && !c.ended)
          c.kind == crop.kind &&
                  farm.geometryOf(c) != null &&
                  areaOf(farm.geometryOf(c)!, fit) >= 100
              ? farm.giveUp(c, fit) ?? c
              : c,
      Crop(
        id: crop.id,
        name: crop.name,
        season: crop.season,
        kind: crop.kind,
        sownOn: crop.sownOn,
        parts: [part],
      ),
    ]);
    if (used <= parcel.area) return null;
    return Text(
      t('parcel.over', {
        'used': formatHectares(used),
        'area': formatHectares(parcel.area),
      }),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    );
  }

  String _part(CropPart p) => t('area.part', {
    'number': farm.allParcels.firstWhere((x) => x.id == p.parcelId).number,
    'area': formatArea(p.area * 100),
  });

  List<CropPart> _partsOf(Rings shape) => [
    for (final p in farm.parcels)
      if ((areaOf(shape, parseOutline(p.outline)) / 100).round() case final ares
          when ares >= minPiece)
        CropPart(p.id, ares > p.area ? p.area : ares),
  ];

  Widget _map(
    Crop crop,
    Rings? shape,
    List<(String, Rings)> grounds,
    List<GeoPoint> around,
  ) {
    final lats = around.map((p) => p.lat), lons = around.map((p) => p.lon);
    final lat = (lats.reduce(min) + lats.reduce(max)) / 2;
    final lon = (lons.reduce(min) + lons.reduce(max)) / 2;
    final drawing = _mode == _Mode.split || _mode == _Mode.draw;
    final near = _mode == _Mode.merge && shape != null
        ? _neighbours(crop, shape)
        : const <Crop>[];
    return ZoomMap(
      // room around the field, for a line to start and end outside it
      fit: [
        for (final p in around)
          (lat: lat + (p.lat - lat) * 1.35, lon: lon + (p.lon - lon) * 1.35),
      ],
      onTap: (at, view) {
        final p = view.fromCanvas(at.dx, at.dy);
        if (drawing && _rectangle) {
          _corner(_placed(at, view, _borders(crop)));
        } else if (drawing) {
          final borders = _borders(crop);
          final placed = _placed(at, view, borders);
          setState(() {
            if (_snap && _mode == _Mode.draw && _points.isNotEmpty) {
              _points.addAll(borderBetween(_points.last, placed, borders));
            }
            _points.add(placed);
          });
        } else if (_mode == _Mode.merge) {
          final hit = near
              .where((c) => insideOutline(p, farm.geometryOf(c)!))
              .firstOrNull;
          if (hit != null) _merge(crop, hit);
        }
      },
      // a point already set can be moved; elsewhere the finger moves the map
      onDragStart: (at, view) {
        _held = null;
        if (!drawing) return false;
        for (final (i, p) in _points.indexed) {
          final (x, y) = view.toCanvas(p);
          if ((Offset(x, y) - at).distance < 36) _held = i;
        }
        return _held != null;
      },
      onDrag: (at, view) {
        if (_held case final i?) {
          final placed = _placed(at, view, _borders(crop));
          setState(() => _points[i] = placed);
        }
      },
      overlay: (view) => CustomPaint(
        painter: _ShapePainter(
          view,
          grounds,
          [
            for (final c in _others)
              if (c.season == crop.season && !c.ended && c.id != crop.id)
                if (farm.geometryOf(c) case final rings?)
                  (
                    rings,
                    near.any((n) => n.id == c.id)
                        ? const Color(0xAAFFB300)
                        : const Color(0x55E2B84F),
                    c.name,
                  ),
            if (shape != null) (shape, const Color(0x771447FF), crop.name),
          ],
          [..._points],
          _mode == _Mode.draw,
        ),
      ),
    );
  }

  Future<void> _draw(Crop crop, List<CropPart> parts, Rings fit) async {
    final others = await makeRoomFor(
      context,
      farm,
      crop,
      fit,
      title: t('shape.draw.save'),
      question: t('shape.draw.question', {
        'old': formatHectares(crop.area),
        'list': parts.map(_part).join('\n'),
      }),
      ask: true,
    );
    if (others == null || !mounted) return;
    others.forEach(farm.saveCrop);
    farm.saveCrop(
      Crop.fromJson(crop.id, {
        ...crop.toJson(),
        'parts': [for (final p in parts) p.toJson()],
        'shape': wktOf(fit),
      }),
    );
    _switch(_Mode.view);
  }

  /// The larger of two crops gives up what the smaller one covers.
  Future<void> _fix(Crop a, Crop b) async {
    final (small, large) = a.area <= b.area ? (a, b) : (b, a);
    final ground = farm.geometryOf(small)!;
    final left = farm.giveUp(large, ground);
    final yes = await confirm(
      context,
      t('overlap.fix'),
      left == null
          ? t('overlap.whole', {'name': large.name})
          : t('cut.less', {
              'list':
                  '${large.name}: ${formatArea(large.area * 100)} → ${formatArea(left.area * 100)}',
            }),
      t('action.save'),
    );
    if (yes && left != null) farm.saveCrop(left);
  }

  Future<void> _split(Crop crop, (Rings, Rings) pieces) async {
    final label = nextPlotLabel(
      farm.crops.where((c) => c.season == crop.season),
    );
    final yes = await confirm(
      context,
      t('shape.split'),
      t('shape.split.question', {'name': crop.name, 'label': label}),
      t('shape.finish'),
    );
    if (!yes || !mounted) return;
    farm.splitDrawn(crop, pieces.$1, pieces.$2, label);
    _switch(_Mode.view);
  }

  Future<void> _merge(Crop crop, Crop other) async {
    // eWniosekPlus leaves a merged parcel without a plant until one is chosen
    final names = {
      crop.name,
      other.name,
      for (final key in cropCatalog.keys) t(key),
    };
    final name = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(t('shape.merge.plant')),
        children: [
          for (final n in names)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, n),
              child: Text(n),
            ),
        ],
      ),
    );
    if (name == null || !mounted) return;
    final eppo = [crop, other].where((c) => c.name == name).firstOrNull?.eppo;
    farm.mergeDrawn(
      crop,
      other,
      name,
      eppo ??
          cropCatalog.entries
              .where((e) => t(e.key) == name)
              .map((e) => e.value)
              .firstOrNull ??
          '',
    );
    _switch(_Mode.view);
  }
}

class _ShapePainter extends CustomPainter {
  const _ShapePainter(
    this.view,
    this.parcels,
    this.crops,
    this.points,
    this.closed,
  );

  final MapView view;
  final List<(String, Rings)> parcels;
  final List<(Rings, Color, String)> crops;
  final List<GeoPoint> points;
  final bool closed;

  Offset _at(GeoPoint p) {
    final (x, y) = view.toCanvas(p);
    return Offset(x, y);
  }

  Path _path(Rings rings) {
    final path = Path()..fillType = PathFillType.evenOdd;
    for (final ring in rings) {
      path.addPolygon([for (final p in ring) _at(p)], true);
    }
    return path;
  }

  void _label(Canvas canvas, String text, Offset middle) {
    final label = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Colors.black,
          backgroundColor: Color(0xB3FFFFFF),
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, middle - Offset(label.width / 2, label.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white;
    for (final (number, rings) in parcels) {
      final path = _path(rings);
      canvas.drawPath(path, line);
      _label(canvas, number, path.getBounds().topCenter + const Offset(0, 12));
    }
    for (final (rings, colour, name) in crops) {
      final path = _path(rings);
      canvas.drawPath(path, Paint()..color = colour);
      canvas.drawPath(path, line);
      _label(canvas, name, path.getBounds().center);
    }
    if (points.isEmpty) return;
    final drawn = Path()..addPolygon([for (final p in points) _at(p)], closed);
    canvas.drawPath(
      drawn,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFFFF2D2D),
    );
    for (final p in points) {
      canvas.drawCircle(_at(p), 8, Paint()..color = Colors.white);
      canvas.drawCircle(_at(p), 5, Paint()..color = const Color(0xFFFF2D2D));
    }
  }

  @override
  bool shouldRepaint(_ShapePainter old) => true;
}
