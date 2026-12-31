import '../../data/maps/crop_shapes.dart';

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/core/store.dart';
import '../../domain/fields/crop_catalog.dart';
import '../../domain/fields/cut.dart';
import '../../domain/fields/geo.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';
import '../common/widgets.dart';
import 'zoom_map.dart';
import '../common/stage.dart';
import '../../domain/fields/shapes.dart';

/// Draws a rectangle over the parcels and makes a crop of what it covers.
class CutPage extends StatefulWidget {
  const CutPage({super.key, required this.farm, required this.parcel});

  final Farm farm;
  final Parcel parcel;

  @override
  State<CutPage> createState() => _CutState();
}

class _CutState extends State<CutPage> {
  final _name = TextEditingController();
  final _width = TextEditingController();
  final _length = TextEditingController();
  GeoPoint? _centre;
  double _angle = 0;

  /// The corner a new rectangle started from, or where it is being held.
  Offset? _from, _held;

  /// The rectangle before the finger came, for a pinch to give it back.
  (GeoPoint?, String, String)? _before;

  late final List<Parcel> _parcels = [
    for (final p in widget.farm.parcels)
      if (p.outline.isNotEmpty) p,
  ];

  @override
  void dispose() {
    _name.dispose();
    _width.dispose();
    _length.dispose();
    super.dispose();
  }

  double _metres(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '.')) ?? 0;

  List<GeoPoint> get _rect {
    final centre = _centre;
    final w = _metres(_width), l = _metres(_length);
    return centre == null || w <= 0 || l <= 0
        ? const []
        : rectangle(centre, w, l, _angle);
  }

  void _start(Offset at, MapView view) {
    _before = (_centre, _width.text, _length.text);
    final rect = _rect;
    if (rect.isNotEmpty &&
        insideOutline(view.fromCanvas(at.dx, at.dy), [rect])) {
      _held = at;
      _from = null;
    } else {
      _from = at;
      _held = null;
    }
  }

  void _drag(Offset at, MapView view) => setState(() {
    if (_held case final held?) {
      final c = view.toCanvas(_centre!);
      final to = Offset(c.$1, c.$2) + at - held;
      _centre = view.fromCanvas(to.dx, to.dy);
      _held = at;
    } else if (_from case final from?) {
      final middle = (from + at) / 2;
      final centre = view.fromCanvas(middle.dx, middle.dy);
      final flat = Flat(centre);
      final d = flat.toMetres(view.fromCanvas(at.dx, at.dy));
      // the sides follow the angle already set
      final a = _angle * pi / 180;
      _centre = centre;
      _width.text = '${(2 * (d.$1 * cos(a) + d.$2 * sin(a))).abs().round()}';
      _length.text = '${(2 * (d.$2 * cos(a) - d.$1 * sin(a))).abs().round()}';
    }
  });

  void _cancel() {
    if (_before case (final centre, final width, final length)) {
      setState(() {
        _centre = centre;
        _width.text = width;
        _length.text = length;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rect = _rect;
    // ground which is not arable stays out of the rectangle
    var ground = rect.isEmpty ? const <List<GeoPoint>>[] : [rect];
    for (final p in _parcels) {
      ground = without(ground, barrenOf(p));
    }
    final clipped = rect.isNotEmpty && areaOf([rect]) - areaOf(ground) >= 100;
    final parts = clipped
        ? widget.farm.partsOf(ground)
        : cutParts(rect, _parcels);
    final total = parts.fold(0, (sum, p) => sum + p.area);
    final numbers = {for (final p in _parcels) p.id: p.number};
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('cut.title')),
      ),
      body: widget.parcel.outline.isEmpty
          ? PageBody(children: [Text(t('cut.no_outline'))])
          : Column(
              children: [
                // outside the scroll view, so that dragging draws
                SizedBox(
                  height: MediaQuery.sizeOf(context).height * 0.42,
                  child: _map(),
                ),
                Expanded(
                  child: PageBody(
                    children: [
                      Text(t('cut.hint'), style: theme.textTheme.bodySmall),
                      gap,
                      Row(
                        children: [
                          Expanded(child: _side(_width, 'cut.width')),
                          const SizedBox(width: 8),
                          Expanded(child: _side(_length, 'cut.length')),
                        ],
                      ),
                      Text(t('cut.angle', {'angle': _angle.round()})),
                      Slider(
                        min: -90,
                        max: 90,
                        divisions: 180,
                        value: _angle,
                        onChanged: (v) => setState(() => _angle = v),
                      ),
                      if (clipped) Text(t('shape.barren')),
                      if (parts.isEmpty)
                        Text(t('cut.none'))
                      else ...[
                        for (final p in parts)
                          Text(
                            t('area.part', {
                              'number': numbers[p.parcelId]!,
                              'area': formatArea(p.area * 100),
                            }),
                          ),
                        Text(
                          t('area.marked', {'area': formatArea(total * 100)}),
                          style: theme.textTheme.titleMedium,
                        ),
                        if (total < minField)
                          Text(
                            t('cut.small'),
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                      ],
                      gap,
                      SuggestField(
                        controller: _name,
                        label: t('crop.name'),
                        options: [for (final k in cropCatalog.keys) t(k)],
                        onChanged: (_) => setState(() {}),
                      ),
                      gap,
                      FilledButton(
                        onPressed: parts.isEmpty || _name.text.trim().isEmpty
                            ? null
                            : () => _add(
                                parts,
                                clipped ? wktOf(ground) : shapeOf(rect),
                              ),
                        child: Text(t('cut.add')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _side(TextEditingController c, String label) => TextField(
    key: ValueKey(label),
    controller: c,
    keyboardType: decimalKeyboard,
    inputFormatters: decimalInput,
    decoration: InputDecoration(labelText: t(label)),
    onChanged: (_) => setState(() {
      // typed sizes start in the middle of the parcel
      _centre ??= _middle();
    }),
  );

  GeoPoint _middle() {
    final points = parseOutline(widget.parcel.outline).expand((r) => r);
    final view = MapView(points, 100, 100);
    return view.fromCanvas(50, 50);
  }

  Widget _map() {
    // room around the parcel, so that its neighbours can be reached
    final own = parseOutline(widget.parcel.outline).expand((r) => r).toList();
    final middle = _middle();
    final drawn = [
      for (final c in widget.farm.crops)
        if (c.season == widget.farm.season && c.shape.isNotEmpty)
          parseOutline(c.shape),
    ];
    return ZoomMap(
      fit: [
        for (final p in own)
          (
            lat: middle.lat + (p.lat - middle.lat) * 1.6,
            lon: middle.lon + (p.lon - middle.lon) * 1.6,
          ),
      ],
      // one finger draws, two move and zoom the map
      onDragStart: (at, view) {
        _start(at, view);
        return true;
      },
      onDrag: _drag,
      onDragCancel: _cancel,
      overlay: (view) => CustomPaint(
        painter: _CutPainter(
          view,
          [for (final p in _parcels) (p.number, parseOutline(p.outline))],
          drawn,
          _rect,
        ),
      ),
    );
  }

  Future<void> _add(List<CropPart> parts, String outline) async {
    final farm = widget.farm;
    final name = _name.text.trim();
    final cut = Crop(
      id: Store.newId(),
      name: name,
      season: farm.season,
      parts: parts,
      eppo:
          cropCatalog.entries
              .where((e) => t(e.key).toLowerCase() == name.toLowerCase())
              .map((e) => e.value)
              .firstOrNull ??
          '',
      shape: outline,
    );
    final changed = {
      for (final c in makeRoom(cut, farm.parcels, farm.crops)) c.id: c,
    };
    // drawn crops give up exactly what the rectangle covers
    for (final (old, _) in farm.covered(cut, parseOutline(cut.shape))) {
      if (farm.giveUp(old, parseOutline(cut.shape)) case final left?) {
        changed[old.id] = left;
      }
    }
    final smaller = changed.values.toList();
    final list = [
      for (final c in smaller)
        '${c.name}: ${formatHectares(farm.crops.firstWhere((o) => o.id == c.id).area)} → ${formatHectares(c.area)} ha',
    ];
    final yes = await confirm(
      context,
      t('cut.add'),
      [
        t('cut.question', {
          'crop': name,
          'season': farm.season,
          'area': formatHectares(cut.area),
        }),
        if (list.isNotEmpty) t('cut.less', {'list': list.join('\n')}),
      ].join('\n\n'),
      t('rotation.add'),
    );
    if (!yes || !mounted) return;
    for (final c in smaller) {
      farm.saveCrop(c);
    }
    farm.saveCrop(cut);
    Navigator.pop(context);
  }
}

class _CutPainter extends CustomPainter {
  const _CutPainter(this.view, this.parcels, this.drawn, this.rect);

  final MapView view;
  final List<(String, List<List<GeoPoint>>)> parcels;
  final List<List<List<GeoPoint>>> drawn;
  final List<GeoPoint> rect;

  Path _path(List<List<GeoPoint>> rings) {
    final path = Path()..fillType = PathFillType.evenOdd;
    for (final ring in rings) {
      path.addPolygon([
        for (final p in ring) Offset(view.toCanvas(p).$1, view.toCanvas(p).$2),
      ], true);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white;
    for (final (number, rings) in parcels) {
      final path = _path(rings);
      canvas.drawPath(path, Paint()..color = const Color(0x598DBF6A));
      canvas.drawPath(path, line);
      final label = TextPainter(
        text: TextSpan(
          text: number,
          style: const TextStyle(
            color: Colors.black,
            backgroundColor: Color(0xB3FFFFFF),
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(
        canvas,
        path.getBounds().center - Offset(label.width / 2, label.height / 2),
      );
    }
    for (final shape in drawn) {
      canvas.drawPath(_path(shape), Paint()..color = const Color(0x80E2B84F));
    }
    if (rect.isNotEmpty) {
      final path = _path([rect]);
      canvas.drawPath(path, Paint()..color = const Color(0x551447FF));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFF1447FF),
      );
    }
  }

  @override
  bool shouldRepaint(_CutPainter old) => true;
}
