part of 'rotation_page.dart';

/// The parcels with outlines, coloured by the planned crop.
class RotationMapPage extends StatefulWidget {
  const RotationMapPage({super.key, required this.farm, required this.plan});

  final Farm farm;
  final Map<int, List<PlannedField>> plan;

  @override
  State<RotationMapPage> createState() => _RotationMapState();
}

class _RotationMapState extends State<RotationMapPage> {
  late int _year = widget.farm.season;

  @override
  Widget build(BuildContext context) {
    final crops = <String, String>{};
    for (final p in widget.farm.parcels) {
      final key =
          widget.plan[_year]
              ?.where((f) => f.parcel.id == p.id)
              .firstOrNull
              ?.key ??
          _historyOf(widget.farm, p.id)[_year];
      if (key != null) crops[p.id] = key;
    }
    final names = crops.values.toSet().toList()..sort();
    final shapes = [
      for (final p in widget.farm.parcels)
        if (p.outline.isNotEmpty)
          (
            number: p.number,
            rings: parseOutline(p.outline),
            colour: crops[p.id] == null
                ? Colors.grey
                : rotationColor(crops[p.id]!),
          ),
    ];
    final years = {
      widget.farm.season - 2,
      widget.farm.season - 1,
      ...widget.plan.keys,
    }.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: Text(t('rotation.map'))),
      body: PageBody(
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final y in years)
                ChoiceChip(
                  label: Text('$y'),
                  selected: y == _year,
                  onSelected: (_) => setState(() => _year = y),
                ),
            ],
          ),
          gap,
          if (shapes.isEmpty)
            Text(t('rotation.map.none'))
          else
            AspectRatio(
              aspectRatio: 1,
              child: CustomPaint(painter: _RotationPainter(shapes)),
            ),
          for (final key in names)
            ListTile(
              dense: true,
              leading: Icon(
                Icons.square,
                color: cropCatalog.containsKey(key)
                    ? rotationColor(key)
                    : Colors.grey,
              ),
              title: Text(cropCatalog.containsKey(key) ? t(key) : key),
            ),
        ],
      ),
    );
  }
}

typedef _Shape = ({String number, List<List<GeoPoint>> rings, Color colour});

class _RotationPainter extends CustomPainter {
  const _RotationPainter(this.shapes);

  final List<_Shape> shapes;

  @override
  void paint(Canvas canvas, Size size) {
    final points = [
      for (final s in shapes)
        for (final r in s.rings) ...r,
    ];
    if (points.isEmpty) return;
    var west = points.first.lon, east = west;
    var south = points.first.lat, north = south;
    for (final p in points) {
      if (p.lon < west) west = p.lon;
      if (p.lon > east) east = p.lon;
      if (p.lat < south) south = p.lat;
      if (p.lat > north) north = p.lat;
    }
    // in Poland a degree of longitude is about 0.62 of a degree of latitude
    final width = (east - west) * 0.62, height = north - south;
    final scale = size.shortestSide / (width > height ? width : height);
    Offset at(GeoPoint p) =>
        Offset((p.lon - west) * 0.62 * scale, (north - p.lat) * scale);
    for (final s in shapes) {
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final ring in s.rings) {
        path.addPolygon([for (final p in ring) at(p)], true);
      }
      canvas.drawPath(path, Paint()..color = s.colour.withValues(alpha: 0.6));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = s.colour,
      );
      final label = TextPainter(
        text: TextSpan(
          text: s.number,
          style: const TextStyle(color: Colors.black, fontSize: 12),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final centre = path.getBounds().center;
      label.paint(canvas, centre - Offset(label.width / 2, label.height / 2));
    }
  }

  @override
  bool shouldRepaint(_RotationPainter old) => true;
}
