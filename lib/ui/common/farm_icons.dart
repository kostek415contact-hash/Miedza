import 'package:material_ui/material_ui.dart';

/// Icons drawn for the app: outlines on a 24×24 grid.
const _icons = <String, (String, List<(double, double, double)>)>{
  'tractor': ('M3 15V9h7l2 5h7v3M6 9V5h5l1 4', [(7, 17, 3.5), (18, 18, 2)]),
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
  'harrow': ('M3 7h18M6 7v11M10 7v11M14 7v11M18 7v11', []),
  'roller': ('M4 10h16v8H4zM12 10V5h6', []),
  'mower': (
    'M3 19h18M5 19c0-6 3-9 5-9M11 19c0-8 3-13 7-14M17 19c0-4 1-6 3-7',
    [],
  ),
  'water': ('M12 3c4 5 6 8 6 11c0 8-12 8-12 0c0-3 2-6 6-11z', []),
  'weed': ('M12 21V11M12 11C8 11 6 8 6 4M12 11c4 0 6-3 6-7M4 4l16 16', []),
  'spray': (
    'M7 10h8v11H7zM9 10V6h4v4M13 6h3M18 4h.01M20 7h.01M18 10h.01M9 14h4',
    [],
  ),
  'spread': (
    'M6 8c2 1 10 1 12 0l1 13H5zM9 8L7 3h10l-2 5M9 15c2-3 4-3 6 0c-2 3-4 3-6 0z',
    [],
  ),
  'seed': (
    'M12 13c-5 0-7-3-7-7c5 0 7 3 7 7zM12 13c5 0 7-3 7-7c-5 0-7 3-7 7zM12 13v5M4 21h16',
    [],
  ),
  'plow': (
    'M5 9h8c0 6-3 9-8 10zM3 5h6l3 4M17 19a2.5 2.5 0 1 0 0-.1M13 12l3 5',
    [],
  ),
  'harvest': (
    'M12 3c3 2 3 5 0 7c-3-2-3-5 0-7zM6 9c4 0 6 2 6 5c-4 0-6-2-6-5zM18 9c-4 0-6 2-6 5c4 0 6-2 6-5zM12 10v11',
    [],
  ),
  'cow': (
    'M7 8h10l1 6-3 6H9l-3-6zM7 9L3 6M17 9l4-3M10 13h.01M14 13h.01M10 17h4',
    [],
  ),
  'bull': (
    'M7 9h10l1 6-3 6H9l-3-6zM7 10C4 10 2 8 3 3M17 10c3 0 5-2 4-7'
        'M10 13h.01M14 13h.01',
    [(12, 18, 1.6)],
  ),
  'heifer': (
    'M7 8h10l1 6-3 6H9l-3-6zM8 8L7 5M16 8l1-3M7 10l-4 1 3 2M17 10l4 1-3 2'
        'M10 13h.01M14 13h.01M10 17h4',
    [],
  ),
  'calf': (
    'M8 10c2-2 6-2 8 0l0 5c-1 6-7 6-8 0zM8 11C5 7 3 8 2 11c2 2 4 2 6 1'
        'M16 11c3-4 5-3 6 0c-2 2-4 2-6 1M10 13h.01M14 13h.01M11 17h2',
    [],
  ),
  'boar': (
    'M5.5 8L4 3l5 2.5M18.5 8L20 3l-5 2.5M11 15h.1M13 15h.1'
        'M7 17c-3 1-4-1-3-4M17 17c3 1 4-1 3-4',
    [(12, 13, 8), (12, 15, 3.5)],
  ),
  'piglet': (
    'M8 10L6 6l5 2M16 10l2-4-5 2M11 16h.1M13 16h.1M10 12h.1M14 12h.1',
    [(12, 14, 6), (12, 16, 2.5)],
  ),
  'ram': (
    'M8 8h8l-1 8c-1 4-5 4-6 0zM9 8C7 3 1 4 3 10c1 3 5 3 5 0c0-2-3-2-2 0'
        'M15 8c2-5 8-4 6 2c-1 3-5 3-5 0c0-2 3-2 2 0M10 12h.1M14 12h.1M11 16h2',
    [],
  ),
  'lamb': (
    'M9 11c2-3 4-3 6 0l-1 6c-1 3-3 3-4 0zM9 12l-4 2 4 1M15 12l4 2-4 1'
        'M11 13h.1M13 13h.1M11 17h2',
    [(10, 8, 2), (14, 8, 2)],
  ),
  'buck': (
    'M9 8C9 2 4 1 2 4M15 8c0-6 5-7 7-4M8 9l-5 2 4 2M16 9l5 2-4 2'
        'M8 8h8l-2 8h-4zM10 16l2 6 2-6M10 11h.1M14 11h.1',
    [],
  ),
  'kid': (
    'M10 10L8 6M14 10l2-4M9 11l-5 0 4 4M15 11l5 0-4 4M9 10h6l-1 7-2 3-2-3z'
        'M11 13h.1M13 13h.1',
    [],
  ),
  'map': ('M3 6l6-2 6 2 6-2v14l-6 2-6-2-6 2zM9 4v14M15 6v14', []),
  'mic': (
    'M9 5a3 3 0 0 1 6 0v6a3 3 0 0 1-6 0zM5 11a7 7 0 0 0 14 0M12 18v3',
    [],
  ),
  'store': ('M3 10l9-6 9 6v11H3zM8 21v-7h8v7M8 17h8', []),
  'receipt': (
    'M6 3h12v18l-2-1.5-2 1.5-2-1.5-2 1.5-2-1.5-2 1.5zM9 8h6M9 12h6M9 16h3',
    [],
  ),
  'other': ('M12 5v14M5 12h14', []),
};

/// Draws the small subset of SVG paths used above: M L H V C S A Z.
Path svgPath(String data) {
  final path = Path();
  final tokens = RegExp(r'[MmLlHhVvCcSsAaZz]|-?(?:\d*\.\d+|\d+)')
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
      case 'A':
        // the two flags have to be separated by spaces
        final radius = Radius.elliptical(next(), next());
        final turn = next(), large = next() != 0, sweep = next() != 0;
        at = point();
        path.arcToPoint(
          at,
          radius: radius,
          rotation: turn,
          largeArc: large,
          clockwise: sweep,
        );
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
