/// The orthophoto cut into squares of a fixed grid, so that a part already
/// fetched is used again when the map moves.
library;

import 'dart:math';

import 'geo.dart';

typedef Tile = ({int z, int x, int y});

/// Latitude steps are shorter, so that a tile is close to a square on the
/// ground in Poland.
const _squash = 0.61;

/// Pixels asked from the server for one side of a tile.
const tilePixels = 512;

double _width(int z) => 360 / (1 << z);

({double south, double west, double north, double east}) tileBounds(Tile t) {
  final w = _width(t.z), h = w * _squash;
  return (
    south: -90 + t.y * h,
    west: -180 + t.x * w,
    north: -90 + (t.y + 1) * h,
    east: -180 + (t.x + 1) * w,
  );
}

/// The level at which a tile takes at most about 400 pixels of the screen.
int tileLevel(MapView view) {
  final perDegree = view.width / (view.east - view.west);
  return (log(360 * perDegree / 400) / ln2).ceil().clamp(8, 21);
}

/// The tiles of level [z] which [view] shows.
List<Tile> tilesAt(MapView view, int z) {
  final w = _width(z), h = w * _squash;
  return [
    for (
      var y = ((view.south + 90) / h).floor();
      y <= ((view.north + 90) / h).floor();
      y++
    )
      for (
        var x = ((view.west + 180) / w).floor();
        x <= ((view.east + 180) / w).floor();
        x++
      )
        (z: z, x: x, y: y),
  ];
}

Uri tileUri(Tile t) {
  final b = tileBounds(t);
  return orthoUri(b.south, b.west, b.north, b.east, tilePixels, tilePixels);
}
