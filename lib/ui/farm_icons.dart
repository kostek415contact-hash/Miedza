import 'package:material_ui/material_ui.dart';

/// Icons drawn for the app: outlines on a 24×24 grid with a light fill.
const _icons = <String, (String, List<(double, double, double)>)>{
  'tractor': ('M3 15V9h7l2 5h7v3M6 9V5h5l1 4', [(7, 17, 3.5), (18, 18, 2)]),
  'spray': ('M7 10h8v10H7zM9 10V6h4v4M13 7h4M18 4l2-1M19 7h2M18 10l2 1', []),
  'spread': ('M5 6h14l-4 8H9zM12 14v3M6 19l2-2M12 21v-2M18 19l-2-2', []),
  'cow': (
    'M7 8L3 5l1 5 3 1M17 8l4-3-1 5-3 1M7 8c2-2 8-2 10 0l-1 9c-1 4-7 4-8 0z'
        'M10 12h.1M14 12h.1M10 17h.1M14 17h.1',
    [],
  ),
  'pig': (
    'M5.5 8L4 3l5 2.5M18.5 8L20 3l-5 2.5M11 15h.1M13 15h.1',
    [(12, 13, 8), (12, 15, 3.5)],
  ),
  'sheep': (
    'M8 7C6 4 3 6 5 8M16 7c2-3 5-1 3 1M9 12h.1M15 12h.1M11 16h2'
        'M8 8c2-3 6-3 8 0l-1 8c-1 4-5 4-6 0z',
    [(8, 7, 2), (12, 5, 2.5), (16, 7, 2)],
  ),
  'goat': (
    'M9 8C8 4 5 3 4 4M15 8c1-4 4-5 5-4M8 10l-5 1 4 3M16 10l5 1-4 3'
        'M8 8h8l-2 9-2 4-2-4zM10 12h.1M14 12h.1',
    [],
  ),
  'field': ('M3 20L8 5h8l5 15zM12 5v15M10 5L8 20M14 5l2 15', []),
  'cam': ('M4 8h4l2-3h4l2 3h4v11H4z', [(12, 13, 3.5)]),
  'plow': ('M3 6h13l4 5M7 6l-2 8 6-2zM14 8l-2 9 7-3z', []),
  'harrow': ('M3 7h18M6 7v11M10 7v11M14 7v11M18 7v11', []),
  'seed': (
    'M12 21v-8M12 13c-5 0-7-3-7-7 5 0 7 3 7 7'
        'M12 13c0-4 2-7 7-7 0 4-2 7-7 7',
    [],
  ),
  'harvest': (
    'M3 9h11v7H3zM14 11h5l2 5h-7M17 11V7h3M5 9V5h6v4',
    [(7, 18, 2), (17, 18, 2)],
  ),
  'roller': ('M4 10h16v8H4zM12 10V5h6', []),
  'mower': (
    'M3 19h18M5 19c0-6 3-9 5-9M11 19c0-8 3-13 7-14M17 19c0-4 1-6 3-7',
    [],
  ),
  'water': ('M12 3c4 5 6 8 6 11c0 8-12 8-12 0c0-3 2-6 6-11z', []),
  'weed': ('M12 21V11M12 11C8 11 6 8 6 4M12 11c4 0 6-3 6-7M4 4l16 16', []),
  'map': ('M3 6l6-2 6 2 6-2v14l-6 2-6-2-6 2zM9 4v14M15 6v14', []),
  'other': ('M12 5v14M5 12h14', []),
};

/// Draws the small subset of SVG paths used above: M L H V C S Z.
Path svgPath(String data) {
  final path = Path();
  final tokens = RegExp(r'[MmLlHhVvCcSsZz]|-?(?:\d*\.\d+|\d+)')
      .allMatches(data)
      .map((m) => m[0]!)
      .toList();
  var i = 0;
  var command = '';
  var at = Offset.zero, start = Offset.zero;
  Offset? control;
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp('[A-Za-z]').hasMatch(tokens[i])) command = tokens[i++];
    final relative = command == command.toLowerCase();
    Offset point() => Offset(next(), next()) + (relative ? at : Offset.zero);
    final kind = command.toUpperCase();
    Offset? second;
    switch (kind) {
      case 'M':
        at = start = point();
        path.moveTo(at.dx, at.dy);
        // further pairs are lines
        command = relative ? 'l' : 'L';
      case 'L':
        at = point();
        path.lineTo(at.dx, at.dy);
      case 'H':
        at = Offset(next() + (relative ? at.dx : 0), at.dy);
        path.lineTo(at.dx, at.dy);
      case 'V':
        at = Offset(at.dx, next() + (relative ? at.dy : 0));
        path.lineTo(at.dx, at.dy);
      case 'C' || 'S':
        final first = kind == 'C'
            ? point()
            : control == null
            ? at
            : at * 2 - control;
        second = point();
        final end = point();
        path.cubicTo(first.dx, first.dy, second.dx, second.dy, end.dx, end.dy);
        at = end;
      case 'Z':
        path.close();
        at = start;
    }
    control = second;
  }
  return path;
}

class FarmIcon extends StatelessWidget {
  const FarmIcon(this.name, {super.key, this.size = 24, this.color});

  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _IconPainter(
      name,
      color ?? IconTheme.of(context).color ?? Colors.black,
    ),
  );
}

class _IconPainter extends CustomPainter {
  const _IconPainter(this.name, this.color);

  final String name;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final (data, circles) = _icons[name] ?? _icons['other']!;
    canvas.scale(size.width / 24);
    final path = svgPath(data);
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.22));
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, line);
    for (final (x, y, r) in circles) {
      canvas.drawCircle(Offset(x, y), r, line);
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.name != name || old.color != color;
}
