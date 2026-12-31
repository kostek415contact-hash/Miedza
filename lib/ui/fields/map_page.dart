import 'package:material_ui/material_ui.dart';

import '../../data/maps/class_shapes.dart';
import '../../data/maps/crop_shapes.dart';
import '../../data/core/farm.dart';
import '../../data/maps/uldk.dart';
import '../../domain/fields/class_map.dart';
import '../../domain/fields/free_ground.dart';
import '../../domain/fields/geo.dart';
import '../../domain/fields/models.dart';
import '../../domain/fields/photo.dart';
import '../../domain/fields/shapes.dart';
import '../../l10n/strings.dart';
import '../../version.dart';
import 'parcel_balance.dart';
import 'photo_pages.dart';
import '../common/widgets.dart';
import 'zoom_map.dart';
import '../common/stage.dart';
import '../common/mock.dart';
import 'crop_form.dart';
import '../guide/tour.dart';

part 'map_painter.dart';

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
        bottomNavigationBar: FormFooter(
          mark: 'map.pick',
          label: farm.can('crop') && farm.parcels.isNotEmpty
              ? t('shape.pick')
              : null,
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => CropForm(farm: farm)),
          ),
        ),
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
              TourMark(
                'map.layers',
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (names.isNotEmpty)
                        FilterChip(
                          label: Text(t('map.crops')),
                          selected: _crops && !_classes,
                          onSelected: (v) => setState(() {
                            _crops = v;
                            _classes = false;
                          }),
                        ),
                      FilterChip(
                        label: Text(t('map.classes')),
                        selected: _classes,
                        onSelected: (v) {
                          setState(() => _classes = v);
                          if (v) _fetchClasses();
                        },
                      ),
                      FilterChip(
                        label: Text(t('map.ortho')),
                        tooltip: t('map.ortho_note'),
                        selected: _ortho,
                        onSelected: (v) => setState(() {
                          _ortho = v;
                          _error = null;
                        }),
                      ),
                    ],
                  ),
                ),
              ),
              if (_classes)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(t('map.classes_note')),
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: Text(
                    t('map.total', {
                      'area': '${formatHectares(whole)} ha',
                      'used': '${formatHectares(used)} ha',
                      'free': formatArea(
                        usable > used ? (usable - used) * 100 : 0,
                      ),
                    }),
                  ),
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
                child: TourMark(
                  'map.map',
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
              ),
            ],
            if (photos.isNotEmpty)
              LinkRow(
                label: t('photo.title'),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => PhotosPage(farm: farm),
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
