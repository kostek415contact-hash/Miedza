/// Reads the borders of crops off a map of the application: dark blue lines on
/// an aerial photograph, north up. The map says nothing about where it lies,
/// so its place is found by laying it on the border of the parcel.
library;

import 'dart:math';
import 'dart:typed_data';

import 'cut.dart';
import 'geo.dart';
import 'shapes.dart';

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

/// Finds the fields of a map given as BGRA bytes: what the drawn lines close
/// in and the blue tint of declared crops covers. [walls] are borders known
/// from elsewhere, in pixels, which close a field where no line was found.
Sheet traceSheet(
  Uint8List bgra,
  int width,
  int height, [
  List<List<Point<double>>> walls = const [],
]) {
  final size = width * height;
  final line = _lines(bgra, width, height);
  final found = [
    for (var i = 0; i < size; i++)
      if (line[i] != 0) Point((i % width).toDouble(), (i ~/ width).toDouble()),
  ];
  final wall = _filter(_bridged(line, width, height), width, height, 1, max);
  for (final ring in walls) {
    for (var i = 0; i + 1 < ring.length; i++) {
      final a = ring[i], b = ring[i + 1];
      final steps = max(1, a.distanceTo(b).ceil());
      for (var k = 0; k <= steps; k++) {
        final p = a + (b - a) * (k / steps);
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            final x = p.x.round() + dx, y = p.y.round() + dy;
            if (x >= 0 && y >= 0 && x < width && y < height) {
              wall[y * width + x] = 1;
            }
          }
        }
      }
    }
  }
  final open = Uint8List(size);
  for (var i = 0; i < size; i++) {
    if (wall[i] == 0) open[i] = 1;
  }
  final fields = <Traced>[];
  for (final part in _parts(open, width)) {
    if (part.length < 900) continue;
    var tinted = 0;
    for (final i in part) {
      final b = bgra[i * 4], g = bgra[i * 4 + 1], r = bgra[i * 4 + 2];
      if (b - r >= 8 && b - g >= 1) tinted++;
    }
    if (tinted < part.length * 0.4) continue;
    // what runs out of the picture on two sides is the land around
    var west = false, east = false, north = false, south = false;
    for (final i in part) {
      west |= i % width == 0;
      east |= i % width == width - 1;
      north |= i < width;
      south |= i >= size - width;
    }
    if ([west, east, north, south].where((side) => side).length > 1) continue;
    final field = _whole(part, width, height);
    if (field != null) fields.add(field);
  }
  final step = max(1, found.length ~/ 700);
  return Sheet(width, height, fields, [
    for (var i = 0; i < found.length; i += step) found[i],
  ]);
}

/// The pixels of thin lines: the blue borders of crops and the dark ones of
/// parcels, without the specks of the photograph.
Uint8List _lines(Uint8List bgra, int width, int height) {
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
    final thin = closed[i] - r;
    final navy =
        (b > 50 && b - r > 30 && b - g > 15 && r < 90 && g < 110) ||
        (thin > 28 && b - r >= 18 && r < 140);
    final dark = thin > 25 && r < 100 && b - r >= -5;
    if (navy || dark) line[i] = 1;
  }
  final seen = Uint8List(size);
  for (var start = 0; start < size; start++) {
    if (line[start] == 0 || seen[start] != 0) continue;
    seen[start] = 1;
    final part = [start];
    var west = width, east = 0, north = height, south = 0;
    for (var head = 0; head < part.length; head++) {
      final x = part[head] % width, y = part[head] ~/ width;
      west = min(west, x);
      east = max(east, x);
      north = min(north, y);
      south = max(south, y);
      for (var v = max(0, y - 1); v <= min(height - 1, y + 1); v++) {
        for (var u = max(0, x - 1); u <= min(width - 1, x + 1); u++) {
          final j = v * width + u;
          if (line[j] != 0 && seen[j] == 0) {
            seen[j] = 1;
            part.add(j);
          }
        }
      }
    }
    if (max(east - west, south - north) < 29) {
      for (final i in part) {
        line[i] = 0;
      }
    }
  }
  return line;
}

/// Closes the short breaks of a line, whichever way it runs: letters written
/// across it and shadows of trees.
Uint8List _bridged(Uint8List line, int width, int height) {
  const reach = 22;
  final thick = _filter(line, width, height, 1, max);
  final out = Uint8List.fromList(thick);
  final set = [
    for (var i = 0; i < thick.length; i++)
      if (thick[i] != 0) i,
  ];
  for (var degrees = 0; degrees < 360; degrees += 3) {
    final dx = cos(degrees * pi / 180), dy = sin(degrees * pi / 180);
    final path = [
      for (var k = 1; k <= reach; k++) ((dx * k).round(), (dy * k).round()),
    ];
    for (final i in set) {
      final x = i % width, y = i ~/ width;
      for (var k = 0; k < reach; k++) {
        final u = x + path[k].$1, v = y + path[k].$2;
        if (u < 0 || v < 0 || u >= width || v >= height) break;
        if (thick[v * width + u] == 0) continue;
        for (var j = 0; j < k; j++) {
          out[(y + path[j].$2) * width + x + path[j].$1] = 1;
        }
        break;
      }
    }
  }
  return out;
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

/// The outline of a closed patch, without its holes and out to the middle of
/// the lines around it.
Traced? _whole(List<int> part, int width, int height) {
  const margin = 5;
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
  // holes are what cannot be reached from the edge of the box
  final rest = Uint8List(w * h)..fillRange(0, w * h, 1);
  for (final i in part) {
    rest[(i ~/ width - north) * w + i % width - west] = 0;
  }
  var solid = Uint8List(w * h)..fillRange(0, w * h, 1);
  for (final i in _parts(rest, w).first) {
    solid[i] = 0;
  }
  solid = _filter(solid, w, h, 2, max);
  final all = _parts(solid, w).first;
  final ring = _contour(solid, w, all.reduce(min));
  if (ring.length < 3) return null;
  return Traced(all.length, [
    for (final p in _simplify(ring, 3.5))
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

/// Which field is which crop when the size of a pixel is known: [perPixel]
/// ares. Crops of much the same size are told apart by [centred], the letters
/// the map is drawn around. Also returns how bad the reading is.
(Map<String, Traced>, double) assignFields(
  Sheet sheet,
  Map<String, int> areas,
  Set<String> centred,
  double perPixel,
) {
  final labels = areas.keys.toList()
    ..sort((a, b) => areas[b]!.compareTo(areas[a]!));
  if (labels.isEmpty) return (const {}, 0);
  final biggest = areas[labels.first]!;
  final middle = Point(sheet.width / 2, sheet.height / 2);
  final options = [
    for (final label in labels)
      [
        for (final f in sheet.fields)
          if ((f.area * perPixel / areas[label]! - 1).abs() case final off
              when off < (areas[label]! < biggest * 0.05 ? 0.5 : 0.2))
            (f, off),
      ],
  ];
  var best = <String, Traced>{};
  var lowest = double.infinity;
  final chosen = <String, Traced>{};
  void search(int i, double cost) {
    if (cost >= lowest) return;
    if (i == labels.length) {
      final own = [
        for (final e in chosen.entries)
          if (centred.contains(e.key) && areas[e.key]! >= biggest * 0.05)
            ...e.value.ring,
      ];
      final total =
          cost +
          (own.isEmpty
              ? 0.5
              : 3 *
                    Traced(0, own).middle.distanceTo(middle) /
                    middle.magnitude);
      if (total < lowest) (best, lowest) = ({...chosen}, total);
      return;
    }
    for (final (field, off) in options[i]) {
      if (chosen.containsValue(field)) continue;
      chosen[labels[i]] = field;
      search(i + 1, cost + off);
      chosen.remove(labels[i]);
    }
    search(i + 1, cost + 1);
  }

  search(0, 0);
  return (best, lowest);
}

/// Where the pixels of a sheet lie on the earth.
class SheetFit {
  const SheetFit(this.toGeo, this.toPixel, this.metres);

  final GeoPoint Function(Point<double>) toGeo;
  final Point<double> Function(GeoPoint) toPixel;

  /// The side of a pixel.
  final double metres;
}

/// Lays the fields of a sheet on the parcel [outline] and returns where the
/// sheet lies, or null when they do not fit it.
SheetFit? placeFields(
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
  final metres = scale * size;
  return SheetFit(
    (p) {
      final d = turned([p], angle, metres).single;
      return flat.toGeo(d.x + x, d.y + y);
    },
    (p) {
      final (east, north) = flat.toMetres(p);
      final u = (east - x) / metres, v = (north - y) / metres;
      return middle +
          Point(
            u * cos(angle) + v * sin(angle),
            u * sin(angle) - v * cos(angle),
          );
    },
    metres,
  );
}

/// The crops read off one map: their borders on the earth and how bad the
/// reading is. [areas] are all the crops declared on the parcel, [centred] the
/// ones the map is about. Null when the map cannot be laid on the parcel.
(Map<String, List<GeoPoint>>, double)? readSheet(
  Uint8List bgra,
  int width,
  int height,
  Map<String, int> areas,
  Set<String> centred,
  List<List<GeoPoint>> outline,
) {
  final first = traceSheet(bgra, width, height);
  final own = {
    for (final e in areas.entries)
      if (centred.contains(e.key)) e.key: e.value,
  };
  (Map<String, List<GeoPoint>>, double)? best;
  // a few likely fields show where the sheet may lie; then all that were
  // recognised there lay it better, as one crop alone can slide sideways
  for (final guess in [
    ...matchFields(first, areas).take(2),
    ...matchFields(first, own).take(2),
  ]) {
    var fit = placeFields(first, guess, areas, outline);
    if (fit == null) continue;
    for (var round = 0; round < 2 && fit != null; round++) {
      // with the parcel known, its border closes what the lines left open
      final sheet = traceSheet(bgra, width, height, [
        for (final ring in outline) [for (final p in ring) fit.toPixel(p)],
      ]);
      // the border helps where a line is missing and harms where it is a
      // little off, so both readings are weighed
      final perPixel = fit.metres * fit.metres / 100;
      final (closed, left) = assignFields(sheet, areas, centred, perPixel);
      final (open, right) = assignFields(first, areas, centred, perPixel);
      final (found, cost) = left <= right ? (closed, left) : (open, right);
      if (found.isEmpty) break;
      var corners = 0, out = 0;
      final rings = <String, List<GeoPoint>>{};
      for (final e in found.entries) {
        final ring = [
          for (final p in e.value.ring)
            if (fit.toGeo(p) case final at)
              snapToBorders(at, [outline], 4) ?? at,
        ];
        // a patch of the neighbour's land is not the crop
        if (areaOf([ring], outline) < areaOf([ring]) / 2) continue;
        final outside = ring
            .where(
              (p) =>
                  !insideOutline(p, outline) &&
                  snapToBorders(p, [outline], 1) == null,
            )
            .length;
        rings[e.key] = ring;
        corners += ring.length;
        out += outside;
      }
      if (rings.isEmpty) break;
      final total = cost + 8 * out / corners + (found.length - rings.length);
      if (best == null || total < best.$2) best = (rings, total);
      fit = placeFields(first, found, areas, outline);
    }
  }
  return best;
}
