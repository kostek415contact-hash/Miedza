part of 'application_import.dart';

/// The parcels and the drawings of the file on the map, before they are saved.
class _Preview extends StatelessWidget {
  const _Preview(this.parcels, this.declared, this.onPick);

  final List<List<List<GeoPoint>>> parcels;
  final List<DeclaredParcel> declared;
  final void Function(DeclaredParcel) onPick;

  @override
  Widget build(BuildContext context) => ZoomMap(
    fit: [
      for (final p in parcels) ...p.expand((r) => r),
      for (final d in declared) ...d.rings.expand((r) => r),
    ],
    overlay: (view) =>
        CustomPaint(painter: _PreviewPainter(view, parcels, declared)),
    onTap: (at, view) {
      final p = view.fromCanvas(at.dx, at.dy);
      // the smallest one under the finger: a narrow plot lies beside big ones
      final under = [
        for (final d in declared)
          if (d.rings.isNotEmpty &&
              (insideOutline(p, d.rings) ||
                  snapToBorders(p, [d.rings], 4) != null))
            d,
      ]..sort((a, b) => a.area.compareTo(b.area));
      if (under.isNotEmpty) onPick(under.first);
    },
  );
}

class _PreviewPainter extends CustomPainter {
  const _PreviewPainter(this.view, this.parcels, this.declared);

  final MapView view;
  final List<List<List<GeoPoint>>> parcels;
  final List<DeclaredParcel> declared;

  static const _colours = [
    Color(0x99E2B84F),
    Color(0x998E63CE),
    Color(0x99E0604C),
    Color(0x994FA3E2),
    Color(0x9957C27A),
  ];

  Path _path(List<List<GeoPoint>> rings) {
    final path = Path();
    for (final ring in rings) {
      path.addPolygon([
        for (final p in ring)
          if (view.toCanvas(p) case (final x, final y)) Offset(x, y),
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
    for (final rings in parcels) {
      canvas.drawPath(_path(rings), line);
    }
    for (final (i, d) in declared.indexed) {
      if (d.rings.isEmpty) continue;
      final path = _path(d.rings);
      canvas.drawPath(path, Paint()..color = _colours[i % _colours.length]);
      canvas.drawPath(path, line);
      final label = TextPainter(
        text: TextSpan(
          text: d.label,
          style: const TextStyle(
            color: Colors.black,
            backgroundColor: Color(0xCCFFFFFF),
            fontWeight: FontWeight.w800,
            fontSize: 14,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(
        canvas,
        path.getBounds().center - Offset(label.width / 2, label.height / 2),
      );
    }
  }

  @override
  bool shouldRepaint(_PreviewPainter old) => true;
}
