import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/crop_shapes.dart';
import '../data/farm.dart';
import '../domain/autofill.dart';
import '../domain/crop_catalog.dart';
import '../domain/cut.dart';
import '../domain/geo.dart';
import '../domain/models.dart';
import '../domain/shapes.dart';
import '../l10n/strings.dart';
import 'widgets.dart';

enum _Mode { view, split, merge, draw }

/// A crop on the map: splitting it with a line, merging it with a touching
/// one, or drawing where it lies.
class CropShapePage extends StatefulWidget {
  const CropShapePage({super.key, required this.farm, required this.cropId});

  final Farm farm;
  final String cropId;

  @override
  State<CropShapePage> createState() => _ShapeState();
}

class _ShapeState extends State<CropShapePage> {
  var _mode = _Mode.view;
  final _points = <GeoPoint>[];
  int? _held;

  Farm get farm => widget.farm;

  Crop? get _crop => farm.crops.where((c) => c.id == widget.cropId).firstOrNull;

  /// Crops which may be merged with this one.
  List<Crop> _neighbours(Crop crop, Rings shape) => [
    for (final c in farm.crops)
      if (c.id != crop.id &&
          c.season == crop.season &&
          c.kind == crop.kind &&
          !c.ended)
        if (farm.geometryOf(c) case final other? when touching(shape, other)) c,
  ];

  void _switch(_Mode mode) => setState(() {
    _mode = mode;
    _points.clear();
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final crop = _crop;
      if (crop == null) return const Scaffold();
      final theme = Theme.of(context);
      final shape = farm.geometryOf(crop);
      final grounds = [
        for (final p in farm.parcels)
          if (p.outline.isNotEmpty) (p.number, parseOutline(p.outline)),
      ];
      final around = [
        ...?shape?.expand((r) => r),
        for (final part in crop.parts)
          for (final p in farm.allParcels)
            if (p.id == part.parcelId)
              ...parseOutline(p.outline).expand((r) => r),
      ];
      return Scaffold(
        appBar: AppBar(title: Text('${crop.plotLabel} ${crop.name}'.trim())),
        body: around.isEmpty
            ? PageBody(children: [Text(t('cut.no_outline'))])
            : Column(
                children: [
                  SizedBox(
                    height: MediaQuery.sizeOf(context).height * 0.5,
                    child: LayoutBuilder(
                      builder: (context, box) =>
                          _map(box, crop, shape, grounds, around),
                    ),
                  ),
                  Expanded(
                    child: PageBody(
                      children: [
                        Text(
                          '${formatHectares(crop.area)} ha',
                          style: theme.textTheme.titleMedium,
                        ),
                        ..._controls(context, crop, shape),
                      ],
                    ),
                  ),
                ],
              ),
      );
    },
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
      final parts = _points.length < 3
          ? const <CropPart>[]
          : _partsOf([_points]);
      return [
        Text(t('shape.draw.hint')),
        for (final p in parts) Text(_part(p)),
        button(
          'shape.draw.save',
          parts.isEmpty ? null : () => _draw(crop, parts),
          true,
        ),
        undo,
        cancel,
      ];
    }
    if (shape == null) {
      return [
        Text(t('shape.unknown')),
        button('shape.draw', () => _switch(_Mode.draw), true),
      ];
    }
    if (_mode == _Mode.split) {
      final pieces = splitShape(shape, _points);
      return [
        Text(t('shape.split.hint')),
        if (pieces != null)
          Text(
            t('shape.split.areas', {
              'a': (areaOf(pieces.$1) / 10000).toStringAsFixed(2),
              'b': (areaOf(pieces.$2) / 10000).toStringAsFixed(2),
            }),
            style: Theme.of(context).textTheme.titleMedium,
          ),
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
      return [Text(t('shape.merge.hint')), cancel];
    }
    return [
      if (crop.ended)
        Text(t('shape.ended'))
      else ...[
        button('shape.split', () => _switch(_Mode.split), true),
        button(
          'shape.merge',
          _neighbours(crop, shape).isEmpty ? null : () => _switch(_Mode.merge),
        ),
        if (_neighbours(crop, shape).isEmpty) Text(t('shape.merge.none')),
        button('shape.redraw', () => _switch(_Mode.draw)),
      ],
    ];
  }

  String _part(CropPart p) => t('cut.from', {
    'number': farm.allParcels.firstWhere((x) => x.id == p.parcelId).number,
    'area': formatHectares(p.area),
  });

  List<CropPart> _partsOf(Rings shape) => [
    for (final p in farm.parcels)
      if ((areaOf(shape, parseOutline(p.outline)) / 100).round() case final ares
          when ares >= minPiece)
        CropPart(p.id, ares > p.area ? p.area : ares),
  ];

  Widget _map(
    BoxConstraints box,
    Crop crop,
    Rings? shape,
    List<(String, Rings)> grounds,
    List<GeoPoint> around,
  ) {
    final lats = around.map((p) => p.lat), lons = around.map((p) => p.lon);
    final lat = (lats.reduce(min) + lats.reduce(max)) / 2;
    final lon = (lons.reduce(min) + lons.reduce(max)) / 2;
    // room around the field, for a line to start and end outside it
    final view = MapView(
      [
        for (final p in around)
          (lat: lat + (p.lat - lat) * 1.35, lon: lon + (p.lon - lon) * 1.35),
      ],
      box.maxWidth,
      box.maxHeight,
    );
    Offset at(GeoPoint p) {
      final (x, y) = view.toCanvas(p);
      return Offset(x, y);
    }

    final drawing = _mode == _Mode.split || _mode == _Mode.draw;
    final near = _mode == _Mode.merge && shape != null
        ? _neighbours(crop, shape)
        : const <Crop>[];
    return GestureDetector(
      onTapUp: (d) {
        final p = view.fromCanvas(d.localPosition.dx, d.localPosition.dy);
        if (drawing) {
          setState(() => _points.add(p));
        } else if (_mode == _Mode.merge) {
          final hit = near
              .where((c) => insideOutline(p, farm.geometryOf(c)!))
              .firstOrNull;
          if (hit != null) _merge(crop, hit);
        }
      },
      // a point already set can be moved
      onPanStart: !drawing
          ? null
          : (d) {
              _held = null;
              for (final (i, p) in _points.indexed) {
                if ((at(p) - d.localPosition).distance < 36) _held = i;
              }
            },
      onPanUpdate: !drawing
          ? null
          : (d) {
              if (_held case final i?) {
                setState(
                  () => _points[i] = view.fromCanvas(
                    d.localPosition.dx,
                    d.localPosition.dy,
                  ),
                );
              }
            },
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0xFF56704A)),
            Image.network(
              '${view.ortho(1024)}',
              fit: BoxFit.fill,
              errorBuilder: (_, _, _) => const SizedBox(),
            ),
            CustomPaint(
              painter: _ShapePainter(
                view,
                grounds,
                [
                  for (final c in farm.crops)
                    if (c.season == crop.season && !c.ended && c.id != crop.id)
                      if (farm.geometryOf(c) case final rings?)
                        (
                          rings,
                          near.any((n) => n.id == c.id)
                              ? const Color(0xAAFFB300)
                              : const Color(0x55E2B84F),
                          c.name,
                        ),
                  if (shape != null)
                    (shape, const Color(0x771447FF), crop.name),
                ],
                [..._points],
                _mode == _Mode.draw,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _draw(Crop crop, List<CropPart> parts) async {
    final yes = await confirm(
      context,
      t('shape.draw.save'),
      t('shape.draw.question', {
        'old': formatHectares(crop.area),
        'list': parts.map(_part).join('\n'),
      }),
      t('action.save'),
    );
    if (!yes || !mounted) return;
    farm.saveCrop(
      Crop.fromJson(crop.id, {
        ...crop.toJson(),
        'parts': [for (final p in parts) p.toJson()],
        'shape': wktOf([_points]),
      }),
    );
    _switch(_Mode.view);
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
