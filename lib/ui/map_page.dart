import 'package:material_ui/material_ui.dart';

import '../data/class_shapes.dart';
import '../data/crop_shapes.dart';
import '../data/farm.dart';
import '../data/uldk.dart';
import '../domain/class_map.dart';
import '../domain/free_ground.dart';
import '../domain/geo.dart';
import '../domain/models.dart';
import '../domain/photo.dart';
import '../domain/shapes.dart';
import '../l10n/strings.dart';
import '../version.dart';
import 'parcel_balance.dart';
import 'photo_pages.dart';
import 'widgets.dart';
import 'zoom_map.dart';
import 'stage.dart';

/// One colour for each plant, clear over the photo and over a plain ground.
const _cropColours = [
  Color(0xFFE2B84F),
  Color(0xFF4FA3E2),
  Color(0xFFE2624F),
  Color(0xFF8E5FD9),
  Color(0xFF3FBF9A),
  Color(0xFFE27FB4),
  Color(0xFFA9C23F),
  Color(0xFFB08968),
];

/// From the best ground to the poorest.
const _classColours = {
  'RI': Color(0xFF1B5E20),
  'RII': Color(0xFF2E7D32),
  'RIIIa': Color(0xFF558B2F),
  'RIIIb': Color(0xFF7CB342),
  'RIVa': Color(0xFFC0CA33),
  'RIVb': Color(0xFFFDD835),
  'RV': Color(0xFFFB8C00),
  'RVI': Color(0xFFE64A19),
  'RVIz': Color(0xFFBF360C),
};

/// Meadows, pastures and the rest; grey when not named.
Color _classColour(String name) =>
    _classColours[name] ??
    (name.isEmpty
        ? Colors.grey
        : name.startsWith('Ł') || name.startsWith('Ps')
        ? const Color(0xFF26A69A)
        : const Color(0xFF8D6E63));

/// Parcel borders, what grows where and the places of photos, over the orthophoto when asked.
class MapPage extends StatefulWidget {
  const MapPage({super.key, required this.farm, this.classes = fetchClassMap});

  /// Reads the fields of the land classes of a parcel.
  final Future<String> Function(Parcel parcel) classes;

  final Farm farm;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  /// Parcels whose classes were asked for on this page.
  final _asked = <String>{};
  var _askingClasses = false, _classesFailed = false;

  bool _ortho = false, _loading = false, _crops = true, _classes = false;

  Farm get farm => widget.farm;

  /// Why the photo could not be fetched.
  String? _error;

  List<Parcel> get _missing => [
    for (final p in farm.parcels)
      if (p.outline.isEmpty && p.cadastralId.isNotEmpty) p,
  ];

  Future<void> _fetch() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _loading = true);
    final failed = <String>[];
    for (final p in _missing) {
      try {
        final outline = await fetchOutline(p.cadastralId);
        if (!mounted) return;
        if (outline == null) {
          failed.add(p.number);
        } else {
          farm.saveParcel(p.withOutline(outline));
        }
      } catch (_) {
        failed.add(p.number);
      }
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (failed.isNotEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(t('map.failed', {'numbers': failed.join(', ')})),
        ),
      );
    }
  }

  /// Reads the fields of the classes of the parcels which have none yet, and
  /// once in each version those with a field left unnamed, as a newer version
  /// may read more names.
  Future<void> _fetchClasses() async {
    if (_askingClasses || !farm.can('parcel')) return;
    final ids = [
      for (final p in farm.parcels)
        if (p.outline.isNotEmpty &&
            (p.classMap.isEmpty || _unnamed(p)) &&
            _asked.add(p.id))
          p.id,
    ];
    if (ids.isEmpty) return;
    setState(() {
      _askingClasses = true;
      _classesFailed = false;
    });
    for (final id in ids) {
      final parcel = farm.parcels.where((p) => p.id == id).firstOrNull;
      if (parcel == null) continue;
      try {
        final text = await widget.classes(parcel);
        if (!mounted) return;
        final now = farm.parcels.where((p) => p.id == id).firstOrNull;
        if (now != null && text.isNotEmpty) {
          final kept = now.classMap.isEmpty
              ? text
              : classMapText(
                  fillNames(readClassMap(now.classMap), readClassMap(text)),
                );
          if (kept != now.classMap) {
            farm.saveParcel(
              Parcel.fromJson(id, {...now.toJson(), 'class_map': kept}),
            );
          }
          farm.store.setLocal('classes_read_$id', appVersion);
        }
      } catch (_) {
        if (!mounted) return;
        // asked for again when the switch is used next
        _asked.remove(id);
        _classesFailed = true;
      }
    }
    setState(() => _askingClasses = false);
  }

  bool _unnamed(Parcel p) =>
      farm.store.local('classes_read_${p.id}') != appVersion &&
      readClassMap(p.classMap).any((s) => s.name.isEmpty);

  /// A tap on a field of a class lets the user say which one it is.
  Future<bool> _nameClass(Parcel parcel, GeoPoint at) async {
    final shapes = readClassMap(parcel.classMap);
    final i = shapes.indexWhere((s) => insideOutline(at, s.rings));
    if (i < 0 || !farm.can('parcel')) return false;
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                t('map.class_of', {
                  'number': parcel.number,
                  'area': formatArea(shapes[i].area * 100),
                }),
              ),
            ),
            for (final name in classChoices(parcel.soil))
              ListTile(
                leading: Icon(Icons.square, color: _classColour(name)),
                title: Text(name),
                selected: name == shapes[i].name,
                onTap: () => Navigator.pop(sheet, name),
              ),
            ListTile(
              leading: const Icon(Icons.refresh),
              title: Text(t('map.class_again')),
              onTap: () => Navigator.pop(sheet, ''),
            ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return true;
    final now = farm.parcels.where((p) => p.id == parcel.id).firstOrNull;
    if (now == null) return true;
    farm.saveParcel(
      Parcel.fromJson(parcel.id, {
        ...now.toJson(),
        'class_map': chosen.isEmpty
            ? ''
            : classMapText([
                for (final (j, s) in shapes.indexed)
                  if (j == i) s.named(chosen) else s,
              ]),
      }),
    );
    if (chosen.isEmpty) {
      _asked.remove(parcel.id);
      await _fetchClasses();
    }
    return true;
  }

  Future<void> _tap(Offset at, MapView view) async {
    for (final x in farm.photos) {
      if (x.lat == null) continue;
      final (px, py) = view.toCanvas((lat: x.lat!, lon: x.lon!));
      if ((Offset(px, py) - at).distance < 20) {
        openPhoto(context, farm, x);
        return;
      }
    }
    final id = parcelAt(farm, view.fromCanvas(at.dx, at.dy));
    if (id.isEmpty) return;
    final parcel = farm.parcels.firstWhere((p) => p.id == id);
    if (_classes && await _nameClass(parcel, view.fromCanvas(at.dx, at.dy))) {
      return;
    }
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t('parcel.title', {'number': parcel.number}),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final c in farm.crops)
                if (c.season == farm.season && c.areaOn(id) > 0)
                  Text(
                    '${'${c.plotLabel} ${c.name}'.trim()}: '
                    '${formatArea(c.areaOn(id) * 100)}',
                  ),
              ParcelBalance(
                parcel: parcel,
                crops: farm.crops.where((c) => c.season == farm.season),
              ),
              gap,
              OutlinedButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => PhotosPage(farm: farm, parcelId: id),
                    ),
                  );
                },
                child: Text(t('photo.title')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final outlines = {
        for (final p in farm.parcels)
          if (p.outline.isNotEmpty) p.number: parseOutline(p.outline),
      };
      final photos = [
        for (final x in farm.photos)
          if (x.lat != null) x,
      ];
      final points = [
        for (final rings in outlines.values)
          for (final ring in rings) ...ring,
        for (final x in photos) (lat: x.lat!, lon: x.lon!),
      ];
      // what grows now; a crop which is over has left the field
      final season = [
        for (final c in farm.crops)
          if (c.season == farm.season && !c.ended) c,
      ];
      final names = {for (final c in season) c.name}.toList()..sort();
      Color colourOf(String name) =>
          _cropColours[names.indexOf(name) % _cropColours.length];
      // drawn where the crop lies; where nobody knows, only named
      final drawn = <(Rings, Color, String)>[];
      final somewhere = <String, List<String>>{};
      for (final c in season) {
        final shape = farm.geometryOf(c);
        final label = '${c.name}\n${formatArea(c.area * 100)}';
        if (shape != null) {
          drawn.add((shape, colourOf(c.name), label));
          continue;
        }
        for (final part in c.parts) {
          final parcel = farm.parcels
              .where((p) => p.id == part.parcelId)
              .firstOrNull;
          if (parcel == null) continue;
          somewhere
              .putIfAbsent(parcel.number, () => [])
              .add('${c.name} ${formatArea(part.area * 100)}');
        }
      }
      final whole = farm.parcels.fold(0, (sum, p) => sum + p.area);
      // free ground is counted from what can be farmed
      final usable = farm.parcels.fold(0, (sum, p) => sum + p.usable);
      var used = 0;
      for (final p in farm.parcels) {
        used += peakUsage(
          p.id,
          farm.crops.where((c) => c.season == farm.season),
        );
      }
      // free ground, where it is known what lies on the parcel
      final somewhereFree = <String, String>{};
      final open = <(Rings, List<FreePatch>)>[];
      final barren = <(Rings, Rings)>[];
      for (final p in farm.parcels) {
        final outline = outlines[p.number];
        if (outline == null) continue;
        final eligible = parseOutline(p.eligible);
        if (eligible.isNotEmpty) barren.add((outline, eligible));
        if (!_crops || somewhere.containsKey(p.number) || names.isEmpty) {
          continue;
        }
        final ground = eligible.isEmpty ? outline : eligible;
        // the figure of the parcel, the same as in the list of parcels
        final left =
            p.usable -
            peakUsage(p.id, farm.crops.where((c) => c.season == farm.season));
        if (left <= 0) continue;
        final patches = shareFree(
          freeGround(ground, [for (final c in drawn) c.$1]),
          left,
        );
        // too narrow to point at: said beside the number of the parcel
        if (patches.isEmpty) {
          somewhereFree[p.number] = t('map.free_here', {
            'area': formatArea(left * 100),
          });
        }
        open.add((ground, patches));
      }
      final shapes = [
        for (final p in farm.parcels) ...readClassMap(p.classMap),
      ];
      final byClass = <String, int>{};
      for (final s in shapes) {
        byClass[s.name] = (byClass[s.name] ?? 0) + s.area;
      }
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('map.title')),
        ),
        // no scroll view: it would take the gestures of the map
        body: Column(
          children: [
            if (_missing.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(8),
                child: FilledButton(
                  onPressed: _loading ? null : _fetch,
                  child: Text(
                    _loading
                        ? t('uldk.loading')
                        : t('map.fetch', {'count': _missing.length}),
                  ),
                ),
              ),
            if (points.isEmpty)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(t('map.empty'), textAlign: TextAlign.center),
                ),
              )
            else ...[
              SwitchListTile(
                title: Text(t('map.ortho')),
                subtitle: Text(t('map.ortho_note')),
                value: _ortho,
                onChanged: (v) => setState(() {
                  _ortho = v;
                  _error = null;
                }),
              ),
              SwitchListTile(
                title: Text(t('map.classes')),
                subtitle: Text(t('map.classes_note')),
                value: _classes,
                onChanged: (v) {
                  setState(() => _classes = v);
                  if (v) _fetchClasses();
                },
              ),
              if (_classes && _askingClasses) const LinearProgressIndicator(),
              if (_classes && _classesFailed && !_askingClasses)
                Text(t('map.class_error')),
              if (_classes && byClass.isNotEmpty)
                SizedBox(
                  height: 28,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      for (final name in byClass.keys.toList()..sort()) ...[
                        Icon(Icons.square, color: _classColour(name), size: 18),
                        const SizedBox(width: 4),
                        Center(
                          child: Text(
                            '${name.isEmpty ? '?' : name} '
                            '${formatArea(byClass[name]! * 100)}',
                          ),
                        ),
                        const SizedBox(width: 14),
                      ],
                    ],
                  ),
                ),
              if (names.isNotEmpty)
                SwitchListTile(
                  title: Text(t('map.crops')),
                  subtitle: Text(
                    t('map.total', {
                      'area': '${formatHectares(whole)} ha',
                      'used': '${formatHectares(used)} ha',
                      'free': formatArea(
                        usable > used ? (usable - used) * 100 : 0,
                      ),
                    }),
                  ),
                  value: _crops,
                  onChanged: (v) => setState(() => _crops = v),
                ),
              if (_crops && !_classes && names.isNotEmpty)
                SizedBox(
                  height: 28,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      for (final name in names) ...[
                        Icon(Icons.square, color: colourOf(name), size: 18),
                        const SizedBox(width: 4),
                        Center(child: Text(name)),
                        const SizedBox(width: 14),
                      ],
                      const Icon(Icons.texture, color: _freeColour, size: 18),
                      const SizedBox(width: 4),
                      Center(child: Text(t('map.free'))),
                      const SizedBox(width: 14),
                      if (barren.isNotEmpty) ...[
                        const Icon(Icons.square, color: Colors.grey, size: 18),
                        const SizedBox(width: 4),
                        Center(child: Text(t('map.barren'))),
                      ],
                    ],
                  ),
                ),
              if (_ortho && _error != null)
                Text('${t('map.ortho_error')}: $_error'),
              Expanded(
                child: ZoomMap(
                  fit: points,
                  ortho: _ortho,
                  onTap: _tap,
                  onOrthoError: (e) {
                    if (mounted && _error == null) {
                      setState(() => _error = '$e');
                    }
                  },
                  overlay: (view) => CustomPaint(
                    painter: _Painter(
                      view: view,
                      outlines: outlines,
                      excluded: [
                        for (final p in farm.parcels)
                          if (p.excluded.isNotEmpty) parseOutline(p.excluded),
                      ],
                      photos: photos,
                      // the classes are a view of their own
                      classes: _classes ? shapes : const [],
                      free: _classes ? const [] : open,
                      barren: _classes ? const [] : barren,
                      narrowFree: _classes ? const {} : somewhereFree,
                      crops: _crops && !_classes ? drawn : const [],
                      somewhere: _crops && !_classes ? somewhere : const {},
                      colors: Theme.of(context).colorScheme,
                      ortho: _ortho,
                    ),
                  ),
                ),
              ),
            ],
            Padding(
              // room for the round button of the bottom bar
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => PhotosPage(farm: farm),
                    ),
                  ),
                  child: Text(t('photo.title')),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

const _freeColour = Color(0xFFFFC107);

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
