import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../data/maps/crop_shapes.dart';
import '../../data/core/farm.dart';
import '../../domain/fields/geo.dart';
import '../../domain/fields/models.dart';
import '../../domain/fields/shapes.dart';
import 'fields_page.dart';

/// A small drawing of the fields, each in the colour of what grows there. It
/// does not move or zoom: a tap leads to the full map.
class FieldMap extends StatelessWidget {
  const FieldMap({
    super.key,
    required this.farm,
    this.crop,
    this.height = 200,
    this.onTap,
  });

  final Farm farm;

  /// The crop looked at: the drawing is centred on it.
  final Crop? crop;
  final double height;
  final VoidCallback? onTap;

  /// Whether any parcel has a border to draw.
  static bool possible(Farm farm) =>
      farm.parcels.any((p) => p.outline.isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final parcels = [
      for (final p in farm.parcels)
        if (p.outline.isNotEmpty) (p.number, parseOutline(p.outline)),
    ];
    final crops = <(Rings, Color, String)>[
      for (final c in farm.crops)
        if (c.season == farm.season && !c.ended)
          if (farm.geometryOf(c) case final rings?)
            (rings, cropColor(c.name), c.name),
    ];
    final looked = crop == null ? null : farm.geometryOf(crop!);
    return Container(
      height: height,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        border: Border.all(color: colors.outline, width: 2),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: CustomPaint(
          size: Size.infinite,
          painter: _FieldPainter(parcels, crops, looked),
        ),
      ),
    );
  }
}

class _FieldPainter extends CustomPainter {
  const _FieldPainter(this.parcels, this.crops, this.looked);

  final List<(String, Rings)> parcels;
  final List<(Rings, Color, String)> crops;
  final Rings? looked;

  @override
  void paint(Canvas canvas, Size size) {
    final points = [
      for (final ring in looked ?? [for (final p in parcels) ...p.$2]) ...ring,
    ];
    if (points.isEmpty) return;
    final lats = points.map((p) => p.lat), lons = points.map((p) => p.lon);
    final south = lats.reduce(min), north = lats.reduce(max);
    final west = lons.reduce(min), east = lons.reduce(max);
    // a degree of longitude is shorter than one of latitude
    final squeeze = cos(south * pi / 180);
    final width = (east - west) * squeeze, high = north - south;
    final scale =
        min((size.width - 16) / width, (size.height - 16) / high) *
        // some of the neighbours around the field looked at
        (looked == null ? 1 : 0.7);
    final left = (size.width - width * scale) / 2;
    final top = (size.height - high * scale) / 2;
    Path path(Rings rings) {
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final ring in rings) {
        path.addPolygon([
          for (final p in ring)
            Offset(
              left + (p.lon - west) * squeeze * scale,
              top + (north - p.lat) * scale,
            ),
        ], true);
      }
      return path;
    }

    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = Colors.white;
    void label(String text, Path on) {
      final box = on.getBounds();
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: const TextStyle(
            color: Colors.black,
            fontFamily: 'Barlow',
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      if (painter.width < box.width && painter.height < box.height) {
        painter.paint(
          canvas,
          box.center - Offset(painter.width / 2, painter.height / 2),
        );
      }
    }

    for (final (number, rings) in parcels) {
      final shape = path(rings);
      canvas.drawPath(shape, Paint()..color = const Color(0xFFC9A06B));
      canvas.drawPath(shape, edge);
      if (crops.isEmpty) label(number, shape);
    }
    for (final (rings, colour, name) in crops) {
      final shape = path(rings);
      canvas.drawPath(shape, Paint()..color = colour);
      canvas.drawPath(shape, edge);
      label(name, shape);
    }
    if (looked case final rings?) {
      canvas.drawPath(
        path(rings),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Colors.black,
      );
    }
  }

  @override
  bool shouldRepaint(_FieldPainter old) => true;
}
