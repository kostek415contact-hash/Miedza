/// Finds the ground hatched on a map of the application as not eligible for
/// payments: thin light lines running down to the right, evenly spaced.
library;

import 'dart:math';
import 'dart:typed_data';

import 'geo.dart';
import 'map_trace.dart';

/// Pixels from one line of the hatching to the next, counted along a row.
const _period = 16;

/// Marks the hatched pixels of a picture given as BGRA bytes.
Uint8List hatched(Uint8List bgra, int width, int height) {
  final size = width * height;
  final grey = Uint8List(size);
  for (var i = 0; i < size; i++) {
    grey[i] = (bgra[i * 4] + bgra[i * 4 + 1] + bgra[i * 4 + 2]) ~/ 3;
  }
  // lighter than what lies on both sides of it, across the hatching
  final ridge = Uint8List(size);
  for (var y = 3; y < height - 3; y++) {
    for (var x = 3; x < width - 3; x++) {
      final i = y * width + x;
      if (grey[i] - grey[i + 3 * width - 3] > 7 &&
          grey[i] - grey[i - 3 * width + 3] > 7) {
        ridge[i] = 1;
      }
    }
  }
  // and part of a line, not a speck
  final run = Uint8List(size);
  var east = 0.0, north = 0.0, count = 0;
  for (var y = 4; y < height - 4; y++) {
    for (var x = 4; x < width - 4; x++) {
      final i = y * width + x;
      if (ridge[i] == 0) continue;
      var along = 0;
      for (var k = -4; k <= 4; k++) {
        along += ridge[i + k * (width + 1)];
      }
      if (along < 6) continue;
      run[i] = 1;
      final turn = (x - y) % _period * 2 * pi / _period;
      east += cos(turn);
      north += sin(turn);
      count++;
    }
  }
  final mask = Uint8List(size);
  // lines of a field lie anywhere; those of the hatching keep in step
  if (count < 300 || sqrt(east * east + north * north) < count * 0.6) {
    return mask;
  }
  final phase = (atan2(north, east) / (2 * pi) * _period) % _period;
  bool inStep(int x, int y) =>
      (((x - y) - phase + _period / 2) % _period - _period / 2).abs() <= 1.5;

  // the share of the places where a line should run that do have one
  final lines = Int32List((width + 1) * (height + 1));
  final places = Int32List((width + 1) * (height + 1));
  for (var y = 0; y < height; y++) {
    var found = 0, all = 0;
    for (var x = 0; x < width; x++) {
      if (inStep(x, y)) {
        all++;
        found += run[y * width + x];
      }
      final at = (y + 1) * (width + 1) + x + 1;
      lines[at] = lines[at - width - 1] + found;
      places[at] = places[at - width - 1] + all;
    }
  }
  const around = _period ~/ 2;
  for (var y = 0; y < height; y++) {
    final top = max(0, y - around) * (width + 1);
    final bottom = min(height, y + around + 1) * (width + 1);
    for (var x = 0; x < width; x++) {
      final a = max(0, x - around), b = min(width, x + around + 1);
      int sum(Int32List of) =>
          of[bottom + b] - of[top + b] - of[bottom + a] + of[top + a];
      if (sum(lines) > sum(places) * 0.38) mask[y * width + x] = 1;
    }
  }
  return mask;
}

/// The hatched ground within the parcel [outline], on a sheet laid by [fit].
List<List<GeoPoint>> excludedGround(
  Uint8List bgra,
  int width,
  int height,
  SheetFit fit,
  List<List<GeoPoint>> outline,
) {
  final mask = hatched(bgra, width, height);
  _keepInside(mask, width, height, [
    for (final ring in outline) [for (final p in ring) fit.toPixel(p)],
  ]);
  // the parcel lies a metre or so off; slivers along its border go
  final solid = _opened(mask, width, height, 3);
  // at least an are
  final least = (100 / (fit.metres * fit.metres)).round();
  return [
    for (final ring in patchesOf(solid, width, least))
      [for (final p in ring) fit.toGeo(p)],
  ];
}

void _keepInside(
  Uint8List mask,
  int width,
  int height,
  List<List<Point<double>>> rings,
) {
  for (var y = 0; y < height; y++) {
    final crossings = <double>[];
    for (final ring in rings) {
      for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
        final a = ring[i], b = ring[j];
        if ((a.y > y) != (b.y > y)) {
          crossings.add(a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y));
        }
      }
    }
    crossings.sort();
    var next = 0;
    for (var x = 0; x < width; x++) {
      while (next < crossings.length && crossings[next] < x) {
        next++;
      }
      if (next.isEven) mask[y * width + x] = 0;
    }
  }
}

/// Shrinks and grows again, which removes what is narrower than twice [by].
Uint8List _opened(Uint8List mask, int width, int height, int by) {
  Uint8List pass(Uint8List from, int keep) {
    var out = from;
    for (final step in [1, width]) {
      final next = Uint8List(from.length);
      for (var i = 0; i < from.length; i++) {
        var value = out[i];
        for (var k = 1; k <= by; k++) {
          for (final j in [i - k * step, i + k * step]) {
            if (j < 0 || j >= from.length) continue;
            value = keep == 0 ? min(value, out[j]) : max(value, out[j]);
          }
        }
        next[i] = value;
      }
      out = next;
    }
    return out;
  }

  return pass(pass(mask, 0), 1);
}
