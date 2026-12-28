import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/updater.dart';
import '../data/uldk.dart';
import '../domain/geo.dart';
import '../domain/models.dart';
import '../domain/photo.dart';
import '../l10n/strings.dart';
import 'photo_pages.dart';
import 'widgets.dart';

/// Parcel borders and the places of photos, over the orthophoto when asked.
class MapPage extends StatefulWidget {
  const MapPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  bool _ortho = false, _loading = false;

  Farm get farm => widget.farm;

  String _orthoUrl = '';
  Future<Uint8List>? _picture;

  /// Fetched by the app's own downloader, which copes with the GUGiK servers
  /// marking plain answers as packed. Asked once for each address.
  Future<Uint8List> _orthoFor(Uri uri) {
    if ('$uri' != _orthoUrl) {
      _orthoUrl = '$uri';
      _picture = download(uri).then((bytes) {
        final picture =
            bytes.length > 2 &&
            (bytes[0] == 255 && bytes[1] == 216 || bytes[0] == 137);
        if (picture) return Uint8List.fromList(bytes);
        // the service explains a refusal in words
        final text = utf8
            .decode(bytes, allowMalformed: true)
            .replaceAll(RegExp(r'<[^>]*>|\s+'), ' ')
            .trim();
        throw FormatException(text.substring(0, min(200, text.length)));
      });
    }
    return _picture!;
  }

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

  void _tap(Offset at, MapView view) {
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
                '${t('parcel.title', {'number': parcel.number})} · '
                '${formatHectares(parcel.area)} ha',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final c in farm.crops)
                if (c.season == farm.season &&
                    c.parts.any((part) => part.parcelId == id))
                  Text(c.name),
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
      return Scaffold(
        appBar: AppBar(title: Text(t('map.title'))),
        body: PageBody(
          children: [
            if (_missing.isNotEmpty) ...[
              FilledButton(
                onPressed: _loading ? null : _fetch,
                child: Text(
                  _loading
                      ? t('uldk.loading')
                      : t('map.fetch', {'count': _missing.length}),
                ),
              ),
              gap,
            ],
            if (points.isEmpty)
              Text(t('map.empty'), textAlign: TextAlign.center)
            else ...[
              SwitchListTile(
                title: Text(t('map.ortho')),
                subtitle: Text(t('map.ortho_note')),
                value: _ortho,
                onChanged: (v) => setState(() {
                  _ortho = v;
                  _orthoUrl = '';
                }),
              ),
              LayoutBuilder(
                builder: (context, box) {
                  final width = box.maxWidth;
                  final height = min(
                    MediaQuery.sizeOf(context).height * 0.6,
                    width * 1.2,
                  );
                  final view = MapView(points, width, height);
                  return ClipRect(
                    child: SizedBox(
                      width: width,
                      height: height,
                      child: InteractiveViewer(
                        maxScale: 8,
                        child: GestureDetector(
                          onTapUp: (d) => _tap(d.localPosition, view),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (_ortho)
                                FutureBuilder<Uint8List>(
                                  future: _orthoFor(
                                    view.ortho(min(1600, (width * 2).round())),
                                  ),
                                  builder: (context, shot) {
                                    if (shot.hasError) {
                                      return Align(
                                        alignment: Alignment.topCenter,
                                        child: Text(
                                          '${t('map.ortho_error')}: ${shot.error}',
                                          textAlign: TextAlign.center,
                                        ),
                                      );
                                    }
                                    final bytes = shot.data;
                                    return bytes == null
                                        ? const Align(
                                            alignment: Alignment.topCenter,
                                            child: LinearProgressIndicator(),
                                          )
                                        : Image.memory(
                                            bytes,
                                            fit: BoxFit.fill,
                                            gaplessPlayback: true,
                                          );
                                  },
                                ),
                              CustomPaint(
                                painter: _Painter(
                                  view: view,
                                  outlines: outlines,
                                  photos: photos,
                                  colors: Theme.of(context).colorScheme,
                                  ortho: _ortho,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
            gap,
            OutlinedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => PhotosPage(farm: farm)),
              ),
              child: Text(t('photo.title')),
            ),
          ],
        ),
      );
    },
  );
}

class _Painter extends CustomPainter {
  _Painter({
    required this.view,
    required this.outlines,
    required this.photos,
    required this.colors,
    required this.ortho,
  });

  final MapView view;
  final Map<String, List<List<GeoPoint>>> outlines;
  final List<FieldPhoto> photos;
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
    for (final MapEntry(key: number, value: rings) in outlines.entries) {
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final ring in rings) {
        path.addPolygon([
          for (final p in ring)
            Offset(view.toCanvas(p).$1, view.toCanvas(p).$2),
        ], true);
      }
      canvas
        ..drawPath(path, fill)
        ..drawPath(path, edge);
      final text = TextPainter(
        text: TextSpan(
          text: number,
          style: TextStyle(
            color: ortho ? Colors.white : colors.onSurface,
            fontWeight: FontWeight.bold,
            shadows: ortho ? const [Shadow(blurRadius: 3)] : null,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(
        canvas,
        path.getBounds().center - Offset(text.width / 2, text.height / 2),
      );
      text.dispose();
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
