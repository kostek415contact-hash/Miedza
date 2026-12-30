import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../data/tile_cache.dart';
import '../domain/geo.dart';
import '../domain/tiles.dart';
import '../l10n/strings.dart';

/// A map which can be zoomed with two fingers, the wheel or buttons and moved
/// with a finger. It is drawn anew at every zoom, so lines and names stay
/// sharp and the orthophoto gains detail.
///
/// It must not sit inside a scroll view, which would take the gestures.
class ZoomMap extends StatefulWidget {
  const ZoomMap({
    super.key,
    required this.fit,
    required this.overlay,
    this.ortho = true,
    this.classes = false,
    this.classesWithin = const [],
    this.onTap,
    this.onDragStart,
    this.onDrag,
    this.onDragCancel,
    this.onOrthoError,
  });

  /// What is seen before any zooming.
  final List<GeoPoint> fit;

  final Widget Function(MapView view) overlay;
  final bool ortho;

  /// The land classes of the register, drawn over everything else.
  final bool classes;

  /// The outlines the classes are shown within; everywhere when empty.
  final List<List<List<GeoPoint>>> classesWithin;
  final void Function(Offset at, MapView view)? onTap;

  /// Whether a finger put down at [at] draws or moves something; if not, it
  /// moves the map.
  final bool Function(Offset at, MapView view)? onDragStart;
  final void Function(Offset at, MapView view)? onDrag;

  /// A second finger came: what the first one did was a pinch.
  final VoidCallback? onDragCancel;
  final void Function(Object error)? onOrthoError;

  static const maxZoom = 20.0;

  @override
  State<ZoomMap> createState() => _ZoomMapState();
}

class _ZoomMapState extends State<ZoomMap> {
  double _zoom = 1;
  GeoPoint? _centre;

  late MapView _base, _view;

  Offset _down = Offset.zero, _focal = Offset.zero;
  double _startZoom = 1;
  var _dragging = false, _pinched = false, _moving = false;
  final _fingers = <int>{};

  late final _photos = _Layer(TileCache.shared);
  late final _classes = _Layer(TileCache.classes);

  MapView _viewFor(double zoom, GeoPoint? centre) =>
      _base.zoomed(zoom, centre ?? _base.centre);

  /// Zooms to [zoom] keeping what is under [from] at [to].
  void _move(double zoom, Offset from, Offset to) {
    final held = _view.fromCanvas(from.dx, from.dy);
    final z = zoom.clamp(1.0, ZoomMap.maxZoom);
    final next = _viewFor(z, _view.centre);
    final there = next.fromCanvas(to.dx, to.dy);
    double within(double v, double low, double high) =>
        v.clamp(min(low, high), max(low, high));
    setState(() {
      _zoom = z;
      _centre = (
        lat: within(
          next.centre.lat + held.lat - there.lat,
          _base.south,
          _base.north,
        ),
        lon: within(
          next.centre.lon + held.lon - there.lon,
          _base.west,
          _base.east,
        ),
      );
      _view = _viewFor(_zoom, _centre);
    });
  }

  /// The finger is up: fetch what is seen now.
  void _settle() => setState(() {
    _moving = false;
    for (final layer in [_photos, _classes]) {
      layer.failed.clear();
      layer.cache.drop();
    }
  });

  void _step(double times) {
    final middle = Offset(_base.width / 2, _base.height / 2);
    _move(_zoom * times, middle, middle);
    _settle();
  }

  void _fitAll() => setState(() {
    _zoom = 1;
    _centre = null;
    _photos.failed.clear();
    _classes.failed.clear();
  });

  void _arrived(_Layer layer, Tile tile, Object? error) {
    if (!mounted) return;
    if (error != null) {
      layer.failed.add(tile);
      widget.onOrthoError?.call(error);
    }
    setState(() {});
  }

  /// A layer of tiles: what is already there from coarser levels below, the level of
  /// this zoom on top.
  List<Widget> _tiles(_Layer layer) {
    final level = tileLevel(_view), first = tileLevel(_base);
    if (!_moving) {
      // the coarse picture of the whole comes first, it stays underneath
      for (final z in {level, first}) {
        for (final tile in tilesAt(z == first ? _base : _view, z)) {
          if (layer.cache[tile] != null || layer.failed.contains(tile)) {
            continue;
          }
          layer.cache.want(
            tile,
            layer.callbacks[tile] ??= (error) => _arrived(layer, tile, error),
          );
        }
      }
    }
    return [
      for (var z = min(first, level) - 1; z <= level + 1; z++)
        for (final tile in tilesAt(_view, z))
          if (layer.cache[tile] case final bytes?) _tile(layer, tile, bytes),
    ];
  }

  Widget _tile(_Layer layer, Tile tile, Uint8List bytes) {
    final b = tileBounds(tile);
    final (left, top) = _view.toCanvas((lat: b.north, lon: b.west));
    final (right, bottom) = _view.toCanvas((lat: b.south, lon: b.east));
    return Positioned(
      key: ValueKey((layer.cache, tile)),
      left: left,
      top: top,
      // a little over, so that no line shows between tiles
      width: right - left + 0.5,
      height: bottom - top + 0.5,
      child: Image.memory(bytes, fit: BoxFit.fill, gaplessPlayback: true),
    );
  }

  Widget _button(IconData icon, String label, VoidCallback onPressed) =>
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: IconButton.filledTonal(
          tooltip: t(label),
          icon: Icon(icon),
          onPressed: onPressed,
        ),
      );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _base = MapView(widget.fit, box.maxWidth, box.maxHeight);
      _view = _viewFor(_zoom, _centre);
      return ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              onPointerDown: (e) {
                // a finger put on a free map starts anew
                if (_fingers.isEmpty) _pinched = false;
                _fingers.add(e.pointer);
                _down = e.localPosition;
              },
              onPointerUp: (e) => _fingers.remove(e.pointer),
              onPointerCancel: (e) => _fingers.remove(e.pointer),
              onPointerSignal: (e) {
                if (e is! PointerScrollEvent) return;
                _move(
                  _zoom * (e.scrollDelta.dy < 0 ? 1.25 : 0.8),
                  e.localPosition,
                  e.localPosition,
                );
                _settle();
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => widget.onTap?.call(d.localPosition, _view),
                onScaleStart: (d) {
                  _moving = true;
                  _focal = d.localFocalPoint;
                  _startZoom = _zoom;
                  if (d.pointerCount > 1) {
                    if (_dragging) widget.onDragCancel?.call();
                    _dragging = false;
                    _pinched = true;
                  } else if (!_pinched) {
                    _dragging = widget.onDragStart?.call(_down, _view) ?? false;
                    // the finger has already travelled a little
                    if (_dragging) widget.onDrag?.call(_focal, _view);
                  }
                },
                onScaleUpdate: (d) {
                  if (_dragging) {
                    widget.onDrag?.call(d.localFocalPoint, _view);
                  } else {
                    _move(_startZoom * d.scale, _focal, d.localFocalPoint);
                  }
                  _focal = d.localFocalPoint;
                },
                onScaleEnd: (d) {
                  _dragging = false;
                  _settle();
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const ColoredBox(color: Color(0xFF56704A)),
                    if (widget.ortho) ..._tiles(_photos),
                    widget.overlay(_view),
                    if (widget.classes)
                      Positioned.fill(
                        child: ClipPath(
                          clipper: widget.classesWithin.isEmpty
                              ? null
                              : _Within(_view, widget.classesWithin),
                          child: Stack(children: _tiles(_classes)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              right: 8,
              bottom: 8,
              child: Column(
                children: [
                  _button(Icons.add, 'map.zoom_in', () => _step(1.6)),
                  _button(Icons.remove, 'map.zoom_out', () => _step(1 / 1.6)),
                  _button(Icons.fit_screen, 'map.zoom_fit', _fitAll),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Cuts a layer to the inside of outlines.
class _Within extends CustomClipper<Path> {
  const _Within(this.view, this.outlines);

  final MapView view;
  final List<List<List<GeoPoint>>> outlines;

  @override
  Path getClip(Size size) {
    final path = Path();
    for (final rings in outlines) {
      final one = Path()..fillType = PathFillType.evenOdd;
      for (final ring in rings) {
        one.addPolygon([
          for (final p in ring)
            if (view.toCanvas(p) case (final x, final y)) Offset(x, y),
        ], true);
      }
      path.addPath(one, Offset.zero);
    }
    return path;
  }

  @override
  bool shouldReclip(_Within old) => true;
}

/// The tiles of one source and what became of asking for them.
class _Layer {
  _Layer(this.cache);

  final TileCache cache;

  /// Not asked for again until the map is moved.
  final failed = <Tile>{};
  final callbacks = <Tile, void Function(Object?)>{};
}
