/// Reads the borders of crops off a map of the application: dark blue lines on
/// an aerial photograph, north up. The map says nothing about where it lies,
/// so its place is found by laying it on the border of the parcel.
library;

import 'dart:math';
import 'dart:typed_data';

import 'cut.dart';
import 'geo.dart';

/// A closed field on the picture, in its pixels.
class Traced {
  const Traced(this.area, this.ring);

  final int area;
  final List<Point<double>> ring;

  Point<double> get middle {
    var west = double.infinity, east = -west, north = west, south = -west;
    for (final p in ring) {
      west = min(west, p.x);
      east = max(east, p.x);
      north = min(north, p.y);
      south = max(south, p.y);
    }
    return Point((west + east) / 2, (north + south) / 2);
  }
}

class Sheet {
  const Sheet(this.width, this.height, this.fields, this.lines);

  final int width, height;
  final List<Traced> fields;

  /// Some of the pixels of the drawn lines.
  final List<Point<double>> lines;
}

/// Finds the fields of a map given as BGRA bytes. A field is a patch of the
/// blue tint the map lays over declared crops, closed in by dark lines.
Sheet traceSheet(Uint8List bgra, int width, int height) {
  final size = width * height;
  final red = Uint8List(size);
  for (var i = 0; i < size; i++) {
    red[i] = bgra[i * 4 + 2];
  }
  // a line is thin and darker than what is on both sides of it
  final closed = _filter(
    _filter(red, width, height, 2, max),
    width,
    height,
    2,
    min,
  );
  final line = Uint8List(size);
  for (var i = 0; i < size; i++) {
    final b = bgra[i * 4], g = bgra[i * 4 + 1], r = bgra[i * 4 + 2];
    final thin = closed[i] - r > 28 && b - r >= 8 && r < 140;
    final navy = b > 50 && b - r > 30 && b - g > 15 && r < 90 && g < 110;
    if (thin || navy) line[i] = 1;
  }
  final found = <Point<double>>[];
  for (final part in _parts(line, width)) {
    if (part.length <= 40) {
      for (final i in part) {
        line[i] = 0;
      }
    } else {
      for (final i in part) {
        found.add(Point((i % width).toDouble(), (i ~/ width).toDouble()));
      }
    }
  }
  final wall = _filter(line, width, height, 2, max);
  final tint = Uint8List(size);
  for (var i = 0; i < size; i++) {
    final b = bgra[i * 4], g = bgra[i * 4 + 1], r = bgra[i * 4 + 2];
    if (b - r >= 12 && b - g >= 3 && r > 60 && wall[i] == 0) tint[i] = 1;
  }
  final opened = _filter(
    _filter(tint, width, height, 1, min),
    width,
    height,
    1,
    max,
  );
  final fields = <Traced>[];
  for (final part in _parts(opened, width)) {
    if (part.length < 900) continue;
    final field = _whole(part, wall, width, height);
    if (field != null) fields.add(field);
  }
  final step = max(1, found.length ~/ 700);
  return Sheet(width, height, fields, [
    for (var i = 0; i < found.length; i += step) found[i],
  ]);
}

/// The smallest or the largest value within [reach] pixels, in a square.
Uint8List _filter(
  Uint8List from,
  int width,
  int height,
  int reach,
  int Function(int, int) pick,
) {
  final across = Uint8List(from.length), out = Uint8List(from.length);
  for (var y = 0; y < height; y++) {
    final row = y * width;
    for (var x = 0; x < width; x++) {
      var v = from[row + x];
      for (var u = max(0, x - reach); u <= min(width - 1, x + reach); u++) {
        v = pick(v, from[row + u]);
      }
      across[row + x] = v;
    }
  }
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      var v = across[y * width + x];
      for (var u = max(0, y - reach); u <= min(height - 1, y + reach); u++) {
        v = pick(v, across[u * width + x]);
      }
      out[y * width + x] = v;
    }
  }
  return out;
}

/// The connected groups of set pixels.
Iterable<List<int>> _parts(Uint8List mask, int width) sync* {
  final seen = Uint8List(mask.length);
  for (var start = 0; start < mask.length; start++) {
    if (mask[start] == 0 || seen[start] != 0) continue;
    seen[start] = 1;
    final part = [start];
    for (var head = 0; head < part.length; head++) {
      final i = part[head], x = i % width;
      for (final (j, inside) in [
        (i - 1, x > 0),
        (i + 1, x < width - 1),
        (i - width, i >= width),
        (i + width, i < mask.length - width),
      ]) {
        if (inside && mask[j] != 0 && seen[j] == 0) {
          seen[j] = 1;
          part.add(j);
        }
      }
    }
    yield part;
  }
}

/// Fills the places where the tint does not show, without going over a line.
Traced? _whole(List<int> part, Uint8List wall, int width, int height) {
  const reach = 24, margin = reach + 2;
  var west = width, east = 0, north = height, south = 0;
  for (final i in part) {
    west = min(west, i % width);
    east = max(east, i % width);
    north = min(north, i ~/ width);
    south = max(south, i ~/ width);
  }
  west -= margin;
  north -= margin;
  final w = east - west + margin + 1, h = south - north + margin + 1;
  int global(int i) {
    final x = west + i % w, y = north + i ~/ w;
    return x < 0 || y < 0 || x >= width || y >= height ? -1 : y * width + x;
  }

  var mask = Uint8List(w * h);
  for (final i in part) {
    mask[(i ~/ width - north) * w + i % width - west] = 1;
  }
  mask = _filter(_filter(mask, w, h, reach, max), w, h, reach, min);
  for (var i = 0; i < mask.length; i++) {
    final at = global(i);
    if (at < 0 || wall[at] != 0) mask[i] = 0;
  }
  var field = const <int>[];
  for (final p in _parts(mask, w)) {
    if (p.length > field.length) field = p;
  }
  if (field.isEmpty) return null;
  // holes are what cannot be reached from the edge of the box
  final rest = Uint8List(w * h)..fillRange(0, w * h, 1);
  for (final i in field) {
    rest[i] = 0;
  }
  final solid = Uint8List(w * h)..fillRange(0, w * h, 1);
  for (final i in _parts(rest, w).first) {
    solid[i] = 0;
  }
  // out to the middle of the line
  solid.setAll(0, _filter(solid, w, h, 3, max));
  final all = _parts(solid, w).first;
  final ring = _contour(solid, w, all.reduce(min));
  if (ring.length < 3) return null;
  return Traced(all.length, [
    for (final p in _simplify(ring, 2.5))
      p + Point(west.toDouble(), north.toDouble()),
  ]);
}

/// Walks around the marked pixels, starting at the topmost one.
List<Point<double>> _contour(Uint8List mark, int width, int start) {
  const around = [
    (1, 0),
    (1, 1),
    (0, 1),
    (-1, 1),
    (-1, 0),
    (-1, -1),
    (0, -1),
    (1, -1),
  ];
  final height = mark.length ~/ width;
  var x = start % width, y = start ~/ width, from = 6;
  final out = <Point<double>>[];
  final limit = mark.length;
  int? second;
  while (out.length < limit) {
    var moved = false;
    for (var k = 0; k < 8; k++) {
      final d = (from + 6 + k) % 8;
      final u = x + around[d].$1, v = y + around[d].$2;
      if (u < 0 || v < 0 || u >= width || v >= height) continue;
      if (mark[v * width + u] == 0) continue;
      // back at the start, about to go the same way again: all round
      if (y * width + x == start) {
        if (second == v * width + u) return out;
        second ??= v * width + u;
      }
      out.add(Point(x.toDouble(), y.toDouble()));
      x = u;
      y = v;
      from = d;
      moved = true;
      break;
    }
    if (!moved) break;
  }
  return out;
}

double _toSegment(Point<double> p, Point<double> a, Point<double> b) {
  final d = b - a;
  final length = d.x * d.x + d.y * d.y;
  final t = length == 0
      ? 0.0
      : (((p.x - a.x) * d.x + (p.y - a.y) * d.y) / length).clamp(0.0, 1.0);
  return p.distanceTo(Point(a.x + d.x * t, a.y + d.y * t));
}

List<Point<double>> _simplify(List<Point<double>> ring, double within) {
  // two far points cut the ring into two open lines
  var far = 0;
  for (var i = 1; i < ring.length; i++) {
    if (ring[i].distanceTo(ring[0]) > ring[far].distanceTo(ring[0])) far = i;
  }
  List<Point<double>> thin(List<Point<double>> points) {
    var worst = 0, distance = 0.0;
    for (var i = 1; i < points.length - 1; i++) {
      final d = _toSegment(points[i], points.first, points.last);
      if (d > distance) (worst, distance) = (i, d);
    }
    if (distance <= within) return [points.first, points.last];
    return [
      ...thin(points.sublist(0, worst + 1)),
      ...thin(points.sublist(worst)).skip(1),
    ];
  }

  final a = thin(ring.sublist(0, far + 1));
  final b = thin([...ring.sublist(far), ring.first]);
  return [...a, ...b.sublist(1, b.length - 1)];
}

/// Which field of the sheet may be which crop, by the declared areas in ares,
/// the likeliest first. The map is centred on the crops it is about. A crop
/// too small or with nothing alike in size is left out.
List<Map<String, Traced>> matchFields(Sheet sheet, Map<String, int> areas) {
  if (sheet.fields.isEmpty || areas.isEmpty) return const [];
  final labels = areas.keys.toList()
    ..sort((a, b) => areas[b]!.compareTo(areas[a]!));
  final middle = Point(sheet.width / 2, sheet.height / 2);
  final biggest = sheet.fields.map((f) => f.area).reduce(max);
  final found = <(double, Map<String, Traced>)>[];
  for (final first in sheet.fields) {
    if (first.area < biggest * 0.2) continue;
    final perPixel = areas[labels.first]! / first.area;
    final chosen = {labels.first: first};
    var cost = 0.0;
    for (final label in labels.skip(1)) {
      Traced? nearest;
      // a patch of a few pixels fits anything that small
      var off = areas[label]! < areas[labels.first]! * 0.05 ? 0.0 : 0.3;
      for (final f in sheet.fields) {
        if (chosen.containsValue(f)) continue;
        final error = (f.area * perPixel / areas[label]! - 1).abs();
        if (error < off) (nearest, off) = (f, error);
      }
      if (nearest != null) chosen[label] = nearest;
      cost += nearest == null ? 1 : off;
    }
    final points = [for (final f in chosen.values) ...f.ring];
    final centre = Traced(0, points).middle;
    cost += 3 * centre.distanceTo(middle) / middle.magnitude;
    found.add((cost, chosen));
  }
  found.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final f in found) f.$2];
}

List<Point<double>> _every(List<Point<double>> points, int step) => [
  for (var i = 0; i < points.length; i += step) points[i],
];

/// Lays the fields of a sheet on the parcel [outline] and returns their rings
/// on the earth, or null when they do not fit it.
Map<String, List<GeoPoint>>? placeFields(
  Sheet sheet,
  Map<String, Traced> fields,
  Map<String, int> areas,
  List<List<GeoPoint>> outline,
) {
  if (fields.isEmpty || outline.isEmpty) return null;
  final flat = Flat(outline.first.first);
  final rings = [
    for (final ring in outline)
      [
        for (final p in ring)
          if (flat.toMetres(p) case (final x, final y)) Point(x, y),
      ],
  ];
  var west = double.infinity, east = -west, south = west, north = -west;
  for (final p in rings.expand((r) => r)) {
    west = min(west, p.x);
    east = max(east, p.x);
    south = min(south, p.y);
    north = max(north, p.y);
  }
  // how far every square metre around the parcel is from its border
  const margin = 40.0;
  final columns = (east - west + 2 * margin).ceil();
  final rowsCount = (north - south + 2 * margin).ceil();
  final near = Float32List(columns * rowsCount)
    ..fillRange(0, columns * rowsCount, 30);
  final inside = Uint8List(columns * rowsCount);
  for (var y = 0; y < rowsCount; y++) {
    for (var x = 0; x < columns; x++) {
      final p = Point(west - margin + x, south - margin + y);
      final at = flat.toGeo(p.x, p.y);
      if (insideOutline(at, outline)) inside[y * columns + x] = 1;
      for (final ring in rings) {
        for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
          final d = _toSegment(p, ring[j], ring[i]);
          if (d < near[y * columns + x]) near[y * columns + x] = d;
        }
      }
    }
  }
  int cell(double x, double y) {
    final u = (x - west + margin).round(), v = (y - south + margin).round();
    return u < 0 || v < 0 || u >= columns || v >= rowsCount
        ? -1
        : v * columns + u;
  }

  final pixels = fields.values.fold(0, (sum, f) => sum + f.area);
  final ground = fields.keys.fold(0, (sum, l) => sum + areas[l]!) * 100.0;
  final scale = sqrt(ground / pixels);
  // the points within the fields and along their borders
  final border = <Point<double>>[
    for (final f in fields.values)
      for (var i = 0, j = f.ring.length - 1; i < f.ring.length; j = i++)
        for (var k = 0; k < 8; k++)
          f.ring[j] + (f.ring[i] - f.ring[j]) * (k / 8),
  ];
  final middle = border.reduce((a, b) => a + b) * (1 / border.length);
  final lines = [...sheet.lines, ...border];

  (double, double, double, double, double)? best;
  List<Point<double>> turned(
    Iterable<Point<double>> points,
    double angle,
    double size,
  ) => [
    for (final p in points)
      if (p - middle case final d)
        // the picture counts downwards, the ground upwards
        Point(
          (d.x * cos(angle) + d.y * sin(angle)) * size,
          (d.x * sin(angle) - d.y * cos(angle)) * size,
        ),
  ];

  double rate(
    List<Point<double>> drawn,
    List<Point<double>> own,
    double dx,
    double dy,
    double tolerance,
  ) {
    var on = 0.0;
    for (final p in drawn) {
      final i = cell(p.x + dx, p.y + dy);
      if (i >= 0 && near[i] < tolerance) on += 1 - near[i] / tolerance;
    }
    var out = 0;
    for (final p in own) {
      final i = cell(p.x + dx, p.y + dy);
      if (i < 0 || inside[i] == 0 && near[i] > 5) out++;
    }
    return on / drawn.length - 3 * out / own.length;
  }

  // the grid of the map is turned a little against true north
  for (var degrees = -2.5; degrees <= 2.5; degrees += 0.5) {
    final angle = degrees * pi / 180;
    // every other point is enough to find the neighbourhood
    final drawn = turned(_every(lines, 3), angle, scale);
    final own = turned(_every(border, 2), angle, scale);
    for (var y = south; y <= north; y += 6) {
      for (var x = west; x <= east; x += 6) {
        final score = rate(drawn, own, x, y, 8);
        if (best == null || score > best.$1) {
          best = (score, x, y, angle, 1.0);
        }
      }
    }
  }
  var (_, x, y, angle, size) = best!;
  for (final step in [2.0, 0.7, 0.25]) {
    var top = -double.infinity;
    var next = (x, y, angle, size);
    for (var a = -2; a <= 2; a++) {
      for (var s = -2; s <= 2; s++) {
        final turn = angle + a * step * 0.15 * pi / 180;
        final grown = size + s * step * 0.004;
        final drawn = turned(lines, turn, scale * grown);
        final own = turned(border, turn, scale * grown);
        for (var i = -3; i <= 3; i++) {
          for (var j = -3; j <= 3; j++) {
            final score = rate(drawn, own, x + i * step, y + j * step, 4);
            if (score > top) {
              top = score;
              next = (x + i * step, y + j * step, turn, grown);
            }
          }
        }
      }
    }
    (x, y, angle, size) = next;
  }
  final own = turned(border, angle, scale * size);
  final within = own.where((p) {
    final i = cell(p.x + x, p.y + y);
    return i >= 0 && (inside[i] != 0 || near[i] <= 5);
  }).length;
  if (within < own.length * 0.9) return null;
  return {
    for (final e in fields.entries)
      e.key: [
        for (final p in turned(e.value.ring, angle, scale * size))
          flat.toGeo(p.x + x, p.y + y),
      ],
  };
}
