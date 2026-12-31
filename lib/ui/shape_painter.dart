part of 'shape_page.dart';

class _ShapePainter extends CustomPainter {
  const _ShapePainter(
    this.view,
    this.parcels,
    this.crops,
    this.points,
    this.closed, {
    this.barren = const [],
    this.counted = const [],
  });

  final MapView view;
  final List<Rings> barren;
  final Rings counted;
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
    for (final rings in barren) {
      if (rings.isNotEmpty) {
        canvas.drawPath(_path(rings), Paint()..color = const Color(0xB0555555));
      }
    }
    if (counted.isNotEmpty) {
      canvas.drawPath(_path(counted), Paint()..color = const Color(0x883FAE5A));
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
