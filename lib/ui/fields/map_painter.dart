part of 'map_page.dart';

class _Painter extends CustomPainter {
  _Painter({
    required this.view,
    required this.outlines,
    required this.excluded,
    required this.classes,
    required this.photos,
    required this.free,
    required this.barren,
    required this.narrowFree,
    required this.crops,
    required this.somewhere,
    required this.colors,
    required this.ortho,
  });

  final MapView view;
  final Map<String, List<List<GeoPoint>>> outlines;

  final List<ClassShape> classes;

  /// Ground which gets no payments, hatched as on the maps of the agency.
  final List<List<List<GeoPoint>>> excluded;
  final List<FieldPhoto> photos;
  final List<(Rings, Color, String)> crops;

  /// Arable ground of a parcel and the pieces of it with nothing sown.
  final List<(Rings, List<FreePatch>)> free;

  /// Outline and arable part of a parcel; the rest of it cannot be farmed.
  final List<(Rings, Rings)> barren;

  /// Free ground of a parcel which lies in strips only.
  final Map<String, String> narrowFree;

  /// Crops of a parcel whose place on it is not known.
  final Map<String, List<String>> somewhere;
  final ColorScheme colors;
  final bool ortho;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      // readable over a picture too
      ..color = ortho ? Colors.yellow : colors.primary;
    final fill = Paint()
      ..color = colors.primary.withValues(alpha: ortho ? 0.08 : 0.2);
    Path pathOf(List<List<GeoPoint>> rings) {
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final ring in rings) {
        path.addPolygon([
          for (final p in ring)
            Offset(view.toCanvas(p).$1, view.toCanvas(p).$2),
        ], true);
      }
      return path;
    }

    void label(String text, Offset middle, {bool small = false}) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: ortho ? Colors.white : colors.onSurface,
            fontWeight: small ? FontWeight.w600 : FontWeight.bold,
            fontSize: small ? 11 : 14,
            shadows: ortho ? const [Shadow(blurRadius: 3)] : null,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        middle - Offset(painter.width / 2, painter.height / 2),
      );
      painter.dispose();
    }

    for (final rings in outlines.values) {
      canvas.drawPath(pathOf(rings), fill);
    }
    for (final (outline, eligible) in barren) {
      canvas.drawPath(
        Path.combine(
          PathOperation.difference,
          pathOf(outline),
          pathOf(eligible),
        ),
        Paint()..color = Colors.grey.withValues(alpha: 0.7),
      );
    }
    for (final (ground, patches) in free) {
      if (patches.isEmpty) continue;
      var rest = pathOf(ground);
      for (final (rings, _, _) in crops) {
        rest = Path.combine(PathOperation.difference, rest, pathOf(rings));
      }
      final box = rest.getBounds();
      final stripe = Paint()
        ..color = _freeColour
        ..strokeWidth = 2;
      canvas
        ..save()
        ..clipPath(rest);
      for (var x = box.left - box.height; x < box.right; x += 7) {
        canvas.drawLine(
          Offset(x, box.bottom),
          Offset(x + box.height, box.top),
          stripe,
        );
      }
      canvas.restore();
    }
    for (final (rings, colour, _) in crops) {
      canvas.drawPath(
        pathOf(rings),
        Paint()..color = colour.withValues(alpha: ortho ? 0.45 : 0.65),
      );
    }
    for (final rings in excluded) {
      final path = pathOf(rings);
      canvas.drawPath(
        path,
        Paint()..color = Colors.grey.withValues(alpha: 0.55),
      );
      final box = path.getBounds();
      final stripe = Paint()
        ..color = Colors.white
        ..strokeWidth = 1.5;
      canvas
        ..save()
        ..clipPath(path);
      for (var x = box.left - box.height; x < box.right; x += 8) {
        canvas.drawLine(
          Offset(x, box.top),
          Offset(x + box.height, box.bottom),
          stripe,
        );
      }
      canvas.restore();
    }
    for (final s in classes) {
      final path = pathOf(s.rings);
      canvas
        ..drawPath(
          path,
          Paint()
            ..color = _classColour(s.name).withValues(alpha: ortho ? 0.6 : 0.8),
        )
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = Colors.white,
        );
    }
    for (final rings in outlines.values) {
      canvas.drawPath(pathOf(rings), edge);
    }
    for (final s in classes) {
      final box = pathOf(s.rings).getBounds();
      if (box.width > 34 && box.height > 26) {
        final middle = pointWithin(s.rings);
        final (x, y) = view.toCanvas(middle);
        label(
          '${s.name.isEmpty ? '?' : s.name}\n${formatArea(s.area * 100)}',
          Offset(x, y),
          small: true,
        );
      }
    }
    for (final (rings, _, name) in crops) {
      final box = pathOf(rings).getBounds();
      // no room for words on a sliver; a tap still tells
      if (box.width > 40 && box.height > 26) {
        label(name, box.center, small: true);
      }
    }
    for (final MapEntry(key: number, value: rings) in outlines.entries) {
      final box = pathOf(rings).getBounds();
      final here = somewhere[number];
      final covered = crops.isNotEmpty || classes.isNotEmpty;
      final narrow = narrowFree[number];
      label(
        here == null || box.width < 60
            ? [number, ?narrow].join('\n')
            : '$number\n${here.join('\n')}',
        // inside the parcel: near its northern end when crops take the middle
        () {
          final at = pointWithin(rings, down: covered ? 0.04 : 0.5);
          final (x, y) = view.toCanvas(at);
          return Offset(x, y);
        }(),
      );
    }
    for (final (_, patches) in free) {
      for (final patch in patches) {
        final (x, y) = view.toCanvas(patch.middle);
        label(
          t('map.free_here', {'area': formatArea(patch.area * 100)}),
          // below the line where the names of crops lie
          Offset(x, y + 30),
          small: true,
        );
      }
    }
    for (final x in photos) {
      final (px, py) = view.toCanvas((lat: x.lat!, lon: x.lon!));
      canvas
        ..drawCircle(Offset(px, py), 7, Paint()..color = Colors.white)
        ..drawCircle(Offset(px, py), 5, Paint()..color = Colors.deepOrange);
    }
  }

  @override
  bool shouldRepaint(_Painter old) => true;
}
