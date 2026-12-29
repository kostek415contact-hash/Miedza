import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../data/updater.dart';
import '../domain/geo.dart';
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

  /// The part whose detailed photo is shown; it follows when a gesture ends.
  MapView? _settled;

  late MapView _base, _view;

  Offset _down = Offset.zero, _focal = Offset.zero;
  double _startZoom = 1;
  var _dragging = false, _pinched = false;
  final _fingers = <int>{};

  final _pictures = <String, Future<Uint8List>>{};

  /// Fetched by the app's own downloader, which copes with the GUGiK servers
  /// marking plain answers as packed.
  Future<Uint8List> _picture(Uri uri) =>
      _pictures['$uri'] ??= download(uri).then((bytes) {
        final picture =
            bytes.length > 2 &&
            (bytes[0] == 255 && bytes[1] == 216 || bytes[0] == 137);
        if (!picture) throw const FormatException('not a picture');
        return Uint8List.fromList(bytes);
      });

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

  void _settle() => setState(() => _settled = _zoom > 1 ? _view : null);

  void _step(double times) {
    final middle = Offset(_base.width / 2, _base.height / 2);
    _move(_zoom * times, middle, middle);
    _settle();
  }

  void _fitAll() => setState(() {
    _zoom = 1;
    _centre = null;
    _settled = null;
  });

  Widget _photo(MapView of, {bool report = false}) {
    final (left, top) = _view.toCanvas((lat: of.north, lon: of.west));
    final (right, bottom) = _view.toCanvas((lat: of.south, lon: of.east));
    return Positioned(
      left: left,
      top: top,
      width: right - left,
      height: bottom - top,
      child: FutureBuilder<Uint8List>(
        future: _picture(of.ortho(min(1600, (of.width * 2).round()))),
        builder: (context, shot) {
          if (shot.hasError && report) {
            final error = shot.error!;
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => widget.onOrthoError?.call(error),
            );
          }
          final bytes = shot.data;
          return bytes == null
              ? const SizedBox()
              : Image.memory(bytes, fit: BoxFit.fill, gaplessPlayback: true);
        },
      ),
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
                    if (widget.ortho) _photo(_base, report: true),
                    if (widget.ortho)
                      if (_settled case final s?) _photo(s),
                    widget.overlay(_view),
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
