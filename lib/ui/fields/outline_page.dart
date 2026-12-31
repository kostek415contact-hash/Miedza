import 'package:material_ui/material_ui.dart';

import '../../domain/fields/cut.dart';
import '../../domain/fields/geo.dart';
import '../../domain/fields/models.dart';
import '../../domain/fields/shapes.dart';
import '../../l10n/strings.dart';
import '../common/widgets.dart';
import 'zoom_map.dart';
import '../common/stage.dart';

/// Corrects the drawing of one declared crop before the import is saved, or
/// draws a crop the file gave no drawing of. Returns the corners.
class OutlinePage extends StatefulWidget {
  const OutlinePage({
    super.key,
    required this.title,
    required this.area,
    required this.ring,
    required this.parcels,
    required this.others,
  });

  final String title;

  /// The declared area, shown next to the drawn one.
  final Ares area;
  final List<GeoPoint> ring;

  /// Borders of the parcels and drawings of the other crops.
  final List<Rings> parcels, others;

  @override
  State<OutlinePage> createState() => _OutlinePageState();
}

class _OutlinePageState extends State<OutlinePage> {
  late final _points = [...widget.ring];
  int? _held;
  final _undo = <List<GeoPoint>>[];

  @override
  void initState() {
    super.initState();
    // a closed ring says its first corner twice
    if (_points.length > 1 && _points.first == _points.last) {
      _points.removeLast();
    }
  }

  void _remember() => _undo.add([..._points]);

  Offset _on(MapView view, GeoPoint p) {
    final (x, y) = view.toCanvas(p);
    return Offset(x, y);
  }

  /// The corner under the finger.
  int? _corner(Offset at, MapView view) {
    int? nearest;
    var best = 28.0;
    for (var i = 0; i < _points.length; i++) {
      final d = (_on(view, _points[i]) - at).distance;
      if (d < best) (nearest, best) = (i, d);
    }
    return nearest;
  }

  /// The side under the finger, by the index of its first corner.
  int? _side(Offset at, MapView view) {
    if (_points.length < 3) return null;
    int? nearest;
    var best = 20.0;
    for (var i = 0; i < _points.length; i++) {
      final a = _on(view, _points[i]);
      final d = _on(view, _points[(i + 1) % _points.length]) - a;
      final length = d.distanceSquared;
      final t = length == 0
          ? 0.0
          : (((at - a).dx * d.dx + (at - a).dy * d.dy) / length).clamp(
              0.0,
              1.0,
            );
      final off = (at - (a + d * t)).distance;
      if (off < best) (nearest, best) = (i, off);
    }
    return nearest;
  }

  GeoPoint _snapped(Offset at, MapView view) {
    final p = view.fromCanvas(at.dx, at.dy);
    final (x, y) = Flat(p).toMetres(view.fromCanvas(at.dx + 18, at.dy));
    return snapToBorders(p, [
          ...widget.parcels,
          ...widget.others,
        ], Offset(x, y).distance) ??
        p;
  }

  void _tap(Offset at, MapView view) => setState(() {
    final corner = _corner(at, view);
    if (corner != null) {
      _held = corner;
      return;
    }
    final side = _side(at, view);
    _remember();
    if (side != null) {
      _points.insert(side + 1, _snapped(at, view));
      _held = side + 1;
    } else if (_points.length < 3) {
      _points.add(_snapped(at, view));
      _held = _points.length - 1;
    } else {
      _undo.removeLast();
      _held = null;
    }
  });

  bool _start(Offset at, MapView view) {
    final corner = _corner(at, view);
    if (corner == null) return false;
    _remember();
    setState(() => _held = corner);
    return true;
  }

  void _drag(Offset at, MapView view) {
    if (_held case final i?) {
      setState(() => _points[i] = _snapped(at, view));
    }
  }

  void _back() => setState(() {
    if (_undo.isEmpty) return;
    _points
      ..clear()
      ..addAll(_undo.removeLast());
    _held = null;
  });

  void _delete() => setState(() {
    if (_held case final i? when i < _points.length) {
      _remember();
      _points.removeAt(i);
      _held = null;
    }
  });

  void _clear() => setState(() {
    _remember();
    _points.clear();
    _held = null;
  });

  @override
  Widget build(BuildContext context) {
    final drawn = _points.length < 3 ? 0.0 : areaOf([_points]);
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(widget.title),
      ),
      body: Column(
        children: [
          Expanded(
            child: ZoomMap(
              fit: [
                if (widget.ring.isNotEmpty)
                  ...widget.ring
                else
                  for (final r in widget.parcels) ...r.expand((x) => x),
              ],
              overlay: (view) => CustomPaint(
                painter: _OutlinePainter(
                  view,
                  [...widget.parcels, ...widget.others],
                  [..._points],
                  _held,
                ),
              ),
              onTap: _tap,
              onDragStart: _start,
              onDrag: _drag,
              onDragCancel: _back,
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    t('outline.area', {
                      'drawn': (drawn / 10000).toStringAsFixed(2),
                      'declared': formatHectares(widget.area),
                    }),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(t('outline.hint')),
                  gap,
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: _undo.isEmpty ? null : _back,
                        child: Text(t('outline.undo')),
                      ),
                      OutlinedButton(
                        onPressed: _held == null ? null : _delete,
                        child: Text(t('outline.delete')),
                      ),
                      OutlinedButton(
                        onPressed: _points.isEmpty ? null : _clear,
                        child: Text(t('outline.clear')),
                      ),
                      FilledButton(
                        onPressed: _points.length < 3
                            ? null
                            : () => Navigator.pop(context, [..._points]),
                        child: Text(t('outline.done')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OutlinePainter extends CustomPainter {
  const _OutlinePainter(this.view, this.around, this.points, this.held);

  final MapView view;
  final List<Rings> around;
  final List<GeoPoint> points;
  final int? held;

  Offset _at(GeoPoint p) {
    final (x, y) = view.toCanvas(p);
    return Offset(x, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = Colors.white;
    for (final rings in around) {
      final path = Path();
      for (final ring in rings) {
        path.addPolygon([for (final p in ring) _at(p)], true);
      }
      canvas.drawPath(path, line);
    }
    if (points.isEmpty) return;
    final corners = [for (final p in points) _at(p)];
    final path = Path()..addPolygon(corners, true);
    canvas.drawPath(path, Paint()..color = const Color(0x66E2B84F));
    canvas.drawPath(
      path,
      line
        ..strokeWidth = 2.5
        ..color = const Color(0xFFFFE08A),
    );
    for (final (i, c) in corners.indexed) {
      canvas.drawCircle(c, i == held ? 10 : 6, Paint()..color = Colors.white);
      canvas.drawCircle(
        c,
        i == held ? 7 : 4,
        Paint()..color = i == held ? Colors.red : Colors.black,
      );
    }
  }

  @override
  bool shouldRepaint(_OutlinePainter old) => true;
}
