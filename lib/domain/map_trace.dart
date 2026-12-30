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
  // the scale bar hides the lines under it; nothing runs out through it
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (_underScale(x, y, width, height)) wall[y * width + x] = 1;
    }
  }
  final open = Uint8List(size);
  for (var i = 0; i < size; i++) {
    if (wall[i] == 0) open[i] = 1;
  }
  final fields = <Traced>[];
  for (final part in _parts(open, width)) {
    // a plot of a few ares is a narrow strip of a few hundred pixels
    if (part.length < 250) continue;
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
    final field = _whole(part, width, height, line);
    if (field != null) {
      // what is left of a rounded corner once the sides lie on their lines
      final ring = _sharpened(
        _onLines(field.ring, line, width, height),
        short: 12,
        long: 18,
        reach: 14,
      );
      // the ends of a narrow strip are short sides too
      final ends = _sharpened(ring, short: 8, long: 10, reach: 10);
      fields.add(Traced(field.area, _straight(ends)));
    }
  }
  final step = max(1, found.length ~/ 700);
  return Sheet(width, height, fields, [
    for (var i = 0; i < found.length; i += step) found[i],
  ]);
}

/// The box with the scale, in the bottom left corner of every map.
bool _underScale(num x, num y, int width, int height, [int margin = 0]) =>
    x < width * 0.232 + margin && y > height * 0.947 - margin;

/// Moves every long side of [ring] onto the middle of the drawn line along it,
/// and puts the corners where those sides meet. Fields on the two sides of a
/// line then share it.
List<Point<double>> _onLines(
  List<Point<double>> ring,
  Uint8List line,
  int width,
  int height,
) {
  final n = ring.length;
  // each side as a point on it and its direction
  final sides = List<(Point<double>, Point<double>)?>.filled(n, null);
  for (var i = 0; i < n; i++) {
    var from = ring[i], to = ring[(i + 1) % n];
    final length = from.distanceTo(to);
    if (length < 12) continue;
    // a short side has less to spare at its ends
    final short = length < 24;
    final margin = short ? 3.0 : 4.0;
    var along = (to - from) * (1 / length);
    var on = from;
    var found = false;
    for (final reach in short ? const [3.0, 2.0] : const [6.0, 2.5]) {
      final near = <Point<double>>[];
      final across = Point(-along.y, along.x);
      final start = (from - on).x * along.x + (from - on).y * along.y;
      // the corners are left out, other lines meet there
      for (var t = margin; t <= length - margin; t += 1) {
        for (var d = -reach; d <= reach; d += 1) {
          final p = on + along * (start + t) + across * d;
          final x = p.x.round(), y = p.y.round();
          if (x >= 0 &&
              y >= 0 &&
              x < width &&
              y < height &&
              line[y * width + x] != 0) {
            near.add(Point(x.toDouble(), y.toDouble()));
          }
        }
      }
      if (near.length < (length - 2 * margin) * 0.8) break;
      final mean = near.reduce((a, b) => a + b) * (1 / near.length);
      var xx = 0.0, xy = 0.0, yy = 0.0;
      for (final p in near) {
        final d = p - mean;
        xx += d.x * d.x;
        xy += d.x * d.y;
        yy += d.y * d.y;
      }
      final angle = atan2(2 * xy, xx - yy) / 2;
      var fitted = Point(cos(angle), sin(angle));
      if (fitted.x * along.x + fitted.y * along.y < 0) fitted = fitted * -1;
      // a line crossing the side is not the line along it
      if ((fitted.x * along.y - fitted.y * along.x).abs() >
          (short ? 0.2 : 0.09)) {
        break;
      }
      (on, along, found) = (mean, fitted, true);
    }
    if (found) sides[i] = (on, along);
  }
  Point<double> dropped(Point<double> p, (Point<double>, Point<double>) side) {
    final (on, along) = side;
    final d = p - on;
    return on + along * (d.x * along.x + d.y * along.y);
  }

  return [
    for (var i = 0; i < n; i++)
      switch ((sides[(i + n - 1) % n], sides[i])) {
        (final a?, final b?) => switch (_meeting(
          a.$1,
          a.$1 + a.$2,
          b.$1,
          b.$1 + b.$2,
        )) {
          final at? when at.distanceTo(ring[i]) <= 14 => at,
          _ => dropped(ring[i], b),
        },
        (final a?, null) => dropped(ring[i], a),
        (null, final b?) => dropped(ring[i], b),
        _ => ring[i],
      },
  ];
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
    // dark blue patches of the photograph are wide, a drawn line is not
    final navy =
        (thin > 12 &&
            b > 50 &&
            b - r > 30 &&
            b - g > 15 &&
            r < 90 &&
            g < 110) ||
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

/// Closes the breaks of a line where letters or shadows lie on it. A pixel is
/// carried on only the way its own line runs, so two lines close to each other
/// stay apart and a narrow strip between them stays open.
Uint8List _bridged(Uint8List line, int width, int height) {
  const reach = 42, around = 8;
  final out = Uint8List.fromList(line);
  bool set(int x, int y) =>
      x >= 0 && y >= 0 && x < width && y < height && line[y * width + x] != 0;
  // the way the line runs at every pixel of one; a patch or a crossing runs
  // no particular way
  final runs = Float32List(width * height)..fillRange(0, width * height, 10);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (!set(x, y)) continue;
      var n = 0, sx = 0, sy = 0, xx = 0, xy = 0, yy = 0;
      for (var v = -around; v <= around; v++) {
        for (var u = -around; u <= around; u++) {
          if (!set(x + u, y + v)) continue;
          n++;
          sx += u;
          sy += v;
          xx += u * u;
          xy += u * v;
          yy += v * v;
        }
      }
      if (n < 7) continue;
      final a = xx / n - sx * sx / (n * n);
      final b = xy / n - sx * sy / (n * n);
      final c = yy / n - sy * sy / (n * n);
      final spread = sqrt((a - c) * (a - c) + 4 * b * b);
      if (a + c - spread > 0.12 * (a + c + spread)) continue;
      runs[y * width + x] = atan2(2 * b, a - c) / 2;
    }
  }
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final angle = runs[y * width + x];
      if (angle > 4) continue;
      final dx = cos(angle), dy = sin(angle);
      for (final sign in const [1, -1]) {
        var open = false;
        for (var k = 1; k <= reach; k++) {
          final u = x + (dx * k * sign).round();
          final v = y + (dy * k * sign).round();
          if (u < 0 || v < 0 || u >= width || v >= height) break;
          if (!set(u, v)) {
            open = true;
          } else if (open) {
            // only the same line beyond the break, not one which crosses
            final other = runs[v * width + u];
            if (other < 4 && sin(other - angle).abs() > 0.2) break;
            for (var j = 1; j < k; j++) {
              out[(y + (dy * j * sign).round()) * width +
                      x +
                      (dx * j * sign).round()] =
                  1;
            }
            break;
          }
        }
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
Traced? _whole(List<int> part, int width, int height, Uint8List line) {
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
  // each step of the walk goes to the nearest pixel of a line, so that the
  // corners are those of the drawing
  final corner = Point(west.toDouble(), north.toDouble());
  final drawn = <Point<double>>[];
  for (final step in ring) {
    final at = step + corner;
    var to = at, nearest = 7.0;
    for (var v = -6; v <= 6; v++) {
      for (var u = -6; u <= 6; u++) {
        final x = at.x.toInt() + u, y = at.y.toInt() + v;
        if (x < 0 || y < 0 || x >= width || y >= height) continue;
        if (line[y * width + x] == 0) continue;
        final d = sqrt(u * u + v * v);
        if (d < nearest) (to, nearest) = (Point(x + 0.0, y + 0.0), d);
      }
    }
    if (drawn.isEmpty || drawn.last != to) drawn.add(to);
  }
  if (drawn.length < 3) return null;
  return Traced(all.length, _sharpened(_simplify(drawn, 2.2)));
}

/// Gives back the corners which tracing has rounded off: a few short sides
/// between two long ones become the point where the long ones meet.
List<Point<double>> _sharpened(
  List<Point<double>> ring, {
  double short = 18,
  double long = 36,
  double reach = 14,
}) {
  final out = [...ring];
  var i = 0;
  while (i < out.length && out.length > 4) {
    final n = out.length;
    Point<double> at(int k) => out[(i + k) % n];
    // the long side ends in at(0); the next long one starts after a few short
    if (at(-1 + n).distanceTo(at(0)) >= long) {
      var j = 0;
      while (j < 4 && at(j).distanceTo(at(j + 1)) < short) {
        j++;
      }
      if (j > 0 && at(j).distanceTo(at(j + 1)) >= long) {
        final meet = _meeting(at(n - 1), at(0), at(j), at(j + 1));
        if (meet != null &&
            meet.distanceTo(at(0)) <= reach &&
            meet.distanceTo(at(j)) <= reach) {
          final from = [for (var k = 1; k <= j; k++) (i + k) % n]
            ..sort((a, b) => b - a);
          out[i] = meet;
          for (final k in from) {
            out.removeAt(k);
          }
        }
      }
    }
    i++;
  }
  return out;
}

/// Takes out what letters and shadows leave on a straight side: corners on
/// the line between their neighbours, and short bumps between two long sides
/// which run on as one line.
List<Point<double>> _straight(List<Point<double>> ring) {
  final out = [...ring];
  for (var again = true; again && out.length > 3;) {
    again = false;
    for (var i = 0; i < out.length && !again; i++) {
      final n = out.length;
      Point<double> at(int k) => out[(i + k + n) % n];
      // how many corners from this one on may go
      for (var count = min(6, n - 3); count > 0; count--) {
        final from = at(-1), to = at(count);
        var short = true, near = true;
        for (var k = 0; k < count; k++) {
          short &= at(k).distanceTo(at(0)) < 45;
          near &= _toSegment(at(k), from, to) <= (count == 1 ? 2 : 8);
        }
        if (count > 1) {
          // a long side on either hand has to run straight on through them
          final before = at(-2), after = at(count + 1);
          near &=
              (before.distanceTo(from) >= 30 &&
                  _toSegment(from, before, to) <= 2.5) ||
              (to.distanceTo(after) >= 30 &&
                  _toSegment(to, from, after) <= 2.5);
        }
        if (!short || !near) continue;
        final gone = [for (var k = 0; k < count; k++) (i + k) % n]
          ..sort((a, b) => b - a);
        for (final k in gone) {
          out.removeAt(k);
        }
        again = true;
        break;
      }
    }
  }
  return out;
}

/// Where the line through [a] and [b] crosses the one through [c] and [d].
Point<double>? _meeting(
  Point<double> a,
  Point<double> b,
  Point<double> c,
  Point<double> d,
) {
  final u = b - a, v = d - c;
  final across = u.x * v.y - u.y * v.x;
  // nearly parallel lines meet far away
  if (across.abs() < 0.2 * u.magnitude * v.magnitude) return null;
  final t = ((c.x - a.x) * v.y - (c.y - a.y) * v.x) / across;
  return a + u * t;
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

/// Pulls what lies close to the border of the parcel onto it; a side with
/// both ends there follows the bends of the border.
List<GeoPoint> _toParcel(
  List<GeoPoint> drawn,
  List<List<GeoPoint>> outline,
  bool Function(GeoPoint) atEdge,
) {
  List<GeoPoint> pulled(double reach) {
    final near = [
      for (final p in drawn) snapToBorders(p, [outline], reach),
    ];
    final out = <GeoPoint>[];
    for (var i = 0; i < drawn.length; i++) {
      final a = near[i], b = near[(i + 1) % drawn.length];
      final p = a ?? drawn[i];
      if (out.isEmpty || out.last != p) out.add(p);
      if (a == null || b == null) continue;
      if (atEdge(a) && atEdge(b)) {
        // the picture ended here, not the crop: the corners beyond it
        final beyond = borderBetween(a, b, [outline], detour: 3);
        if (beyond.every(atEdge)) {
          out.addAll(beyond);
          continue;
        }
      }
      out.addAll(borderBetween(a, b, [outline]));
    }
    return out;
  }

  // a strip narrower than the reach must not be flattened onto the border
  final size = areaOf([drawn]);
  for (final reach in const [6.0, 3.0]) {
    final ring = pulled(reach);
    if (ring.length > 2 && (areaOf([ring]) - size).abs() < size * 0.15) {
      return ring;
    }
    // more ground is right when the picture had cut the crop off
    if (ring.length > 2 && areaOf([ring]) > size && drawn.any(atEdge)) {
      return ring;
    }
  }
  return drawn;
}

/// The outlines of the patches of [mask], in its pixels, holes left out.
/// Patches of fewer than [least] pixels are dropped.
List<List<Point<double>>> patchesOf(Uint8List mask, int width, int least) {
  final out = <List<Point<double>>>[];
  for (final part in _parts(mask, width)) {
    if (part.length < least) continue;
    final alone = Uint8List(mask.length);
    for (final i in part) {
      alone[i] = 1;
    }
    final ring = _contour(alone, width, part.reduce(min));
    if (ring.length < 3) continue;
    final thin = _simplify(ring, 2);
    if (thin.length >= 3) out.add(thin);
  }
  return out;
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
  List<List<GeoPoint>> outline, {
  void Function(SheetFit)? placed,
}) {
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
        final shown = fit;
        final ring = _toParcel(
          [for (final p in e.value.ring) shown.toGeo(p)],
          outline,
          (p) {
            final at = shown.toPixel(p);
            return at.x < 8 ||
                at.y < 8 ||
                at.x > width - 8 ||
                at.y > height - 8 ||
                _underScale(at.x, at.y, width, height, 8);
          },
        );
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
      if (best == null || total < best.$2) {
        best = (rings, total);
        placed?.call(fit);
      }
      fit = placeFields(first, found, areas, outline);
    }
  }
  return best;
}

/// The crops of one parcel, each taken from the map on which its size came out
/// closest to the declared one. [reads] are what [readSheet] found on every map
/// of the parcel, [areas] the declared ares.
Map<String, List<GeoPoint>> bestOfMaps(
  List<(Map<String, List<GeoPoint>>, double)> reads,
  Map<String, int> areas,
  List<List<GeoPoint>> outline,
) {
  if (reads.isEmpty) return {};
  final ranked = [...reads]..sort((a, b) => a.$2.compareTo(b.$2));
  // a map read much worse than the best one may lie wrong altogether
  final trusted = [
    for (final read in ranked)
      if (read.$2 <= ranked.first.$2 + 1.5) read,
  ];
  final labels = areas.keys.toList()
    ..sort((a, b) => areas[b]!.compareTo(areas[a]!));
  final chosen = <String, List<GeoPoint>>{};
  for (final label in labels) {
    var lowest = double.infinity;
    for (final (rings, _) in trusted) {
      final ring = rings[label];
      if (ring == null) continue;
      final size = areaOf([ring]);
      if (chosen.entries.any(
        (o) => o.key != label && areaOf([ring], [o.value]) > size * 0.1,
      )) {
        continue;
      }
      final off = (areaOf([ring], outline) / (areas[label]! * 100) - 1).abs();
      // the better map stays unless another is clearly closer
      if (off < lowest - 0.01) {
        lowest = off;
        chosen[label] = ring;
      }
    }
  }
  return chosen;
}

/// Shifts a long side of every crop, by a few metres at most, until the crop
/// has its declared size to the are. Crops not fitted yet share the move; a
/// fitted one stays, and no crop is grown onto another.
Map<String, List<GeoPoint>> fitToDeclared(
  Map<String, List<GeoPoint>> rings,
  Map<String, int> areas,
  List<List<GeoPoint>> outline,
) {
  if (rings.isEmpty || outline.isEmpty) return rings;
  final flat = Flat(outline.first.first);
  Point<double> metres(GeoPoint p) {
    final (x, y) = flat.toMetres(p);
    return Point(x, y);
  }

  GeoPoint geo(Point<double> p) => flat.toGeo(p.x, p.y);
  final borders = [
    for (final ring in outline) [for (final p in ring) metres(p)],
  ];
  bool onBorder(Point<double> p) => borders.any(
    (ring) => [
      for (var i = 0; i < ring.length; i++)
        _toSegment(p, ring[i], ring[(i + 1) % ring.length]),
    ].any((d) => d < 1),
  );
  double size(List<Point<double>> ring) {
    var sum = 0.0;
    for (var i = 0; i < ring.length; i++) {
      final a = ring[i], b = ring[(i + 1) % ring.length];
      sum += a.x * b.y - b.x * a.y;
    }
    return sum / 2;
  }

  final labels = rings.keys.where(areas.containsKey).toList()
    ..sort((a, b) => areas[b]!.compareTo(areas[a]!));
  Map<String, List<Point<double>>> shapesOf() => {
    for (final e in rings.entries) e.key: [for (final p in e.value) metres(p)],
  };
  double missing(Map<String, List<Point<double>>> shapes, String label) =>
      (size(shapes[label]!).abs() - areas[label]! * 100).abs();

  Map<String, List<Point<double>>> fit(Iterable<String> order) {
    final shapes = shapesOf();
    final fitted = <String>{};
    for (final label in order) {
      final target = areas[label]! * 100.0;
      // a big difference is a misread crop, not something to even out
      if ((target - size(shapes[label]!).abs()).abs() > target * 0.15) continue;
      for (var round = 0; round < 8; round++) {
        final ring = shapes[label]!;
        final n = ring.length;
        final off = target - size(ring).abs();
        if (n < 3 || off.abs() < 5) break;
        // to the outside of the ring, whichever way it goes round
        final turn = size(ring) > 0 ? 1.0 : -1.0;
        // the longest inner side first, then the other ones
        final sides = [for (var i = 0; i < n; i++) i];
        double length(int i) => ring[i].distanceTo(ring[(i + 1) % n]);
        bool inner(int i) => !onBorder((ring[i] + ring[(i + 1) % n]) * 0.5);
        sides.sort((i, j) {
          final x = inner(i), y = inner(j);
          return x == y ? length(j).compareTo(length(i)) : (x ? -1 : 1);
        });
        var moved = false;
        for (final side in sides) {
          final a = ring[side], b = ring[(side + 1) % n];
          final long = length(side);
          if (long < 8) continue;
          // out of the parcel there is nowhere to grow
          if (off > 0 && !inner(side)) continue;
          final out = Point((b.y - a.y) / long, -(b.x - a.x) / long) * turn;
          final shift = out * (off / long).clamp(-4.0, 4.0);
          Point<double> slid(Point<double> corner, Point<double> other) {
            // along the neighbouring side, unless it runs almost the same way
            final meet = _meeting(a + shift, b + shift, other, corner);
            return meet != null && meet.distanceTo(corner) < 12
                ? meet
                : corner + shift;
          }

          final from = slid(a, ring[(side - 1 + n) % n]);
          final to = slid(b, ring[(side + 2) % n]);
          List<Point<double>> follow(List<Point<double>> shape) => [
            for (final p in shape)
              p.distanceTo(a) < 1.5
                  ? from
                  : p.distanceTo(b) < 1.5
                  ? to
                  : p,
          ];
          final mine = [...ring];
          mine[side] = from;
          mine[(side + 1) % n] = to;
          final next = {
            for (final e in shapes.entries)
              e.key: e.key == label
                  ? mine
                  : fitted.contains(e.key)
                  ? e.value
                  : follow(e.value),
          };
          final grown = [for (final p in mine) geo(p)];
          final onto =
              off > 0 &&
              next.entries.any((e) {
                if (e.key == label) return false;
                final other = [for (final p in e.value) geo(p)];
                final before = areaOf(
                  [
                    [for (final p in ring) geo(p)],
                  ],
                  [
                    [for (final p in shapes[e.key]!) geo(p)],
                  ],
                );
                return areaOf([grown], [other]) > before + 10;
              });
          if (onto) continue;
          shapes.addAll(next);
          moved = true;
          break;
        }
        if (!moved) break;
      }
      fitted.add(label);
    }
    return shapes;
  }

  // either order may be the one in which everything adds up
  final start = shapesOf();
  var best = start;
  var lowest = double.infinity;
  for (final shapes in [fit(labels), fit(labels.reversed)]) {
    // when the ground is too small for all of them, one would pay for the
    // others: better to leave the drawings as they were read
    if (labels.any((l) => missing(shapes, l) > missing(start, l) + areas[l]!)) {
      continue;
    }
    final total = labels.fold(0.0, (sum, l) => sum + missing(shapes, l));
    if (total < lowest) (best, lowest) = (shapes, total);
  }
  if (identical(best, start)) return rings;
  return {
    for (final e in best.entries) e.key: [for (final p in e.value) geo(p)],
  };
}

/// A narrow plot is drawn most truly by what its big neighbours leave of the
/// parcel: it then shares their sides, with no slits and no cut corners.
Map<String, List<GeoPoint>> fromNeighbours(
  Map<String, List<GeoPoint>> rings,
  Map<String, int> areas,
  List<List<GeoPoint>> outline,
) {
  if (rings.isEmpty || outline.isEmpty) return rings;
  final biggest = rings.keys.map((l) => areas[l] ?? 0).reduce(max);
  final out = {...rings};
  for (final label in rings.keys) {
    final declared = (areas[label] ?? 0) * 100.0;
    if (declared == 0 || declared > biggest * 10) continue;
    var left = outline;
    for (final e in out.entries) {
      if (e.key != label) left = without(left, [e.value]);
    }
    for (final piece in left) {
      final size = areaOf([piece]);
      if ((size - declared).abs() > declared * 0.15 ||
          areaOf([piece], [rings[label]!]) < size * 0.6) {
        continue;
      }
      out[label] = _unfolded(piece);
    }
  }
  return out;
}

/// Takes out the needles clipping leaves along shared sides.
List<GeoPoint> _unfolded(List<GeoPoint> ring) {
  final out = [...ring];
  if (out.length > 1 && out.first == out.last) out.removeLast();
  final flat = Flat(ring.first);
  for (var again = true; again && out.length > 3;) {
    again = false;
    for (var i = 0; i < out.length; i++) {
      final (ax, ay) = flat.toMetres(out[(i - 1 + out.length) % out.length]);
      final (bx, by) = flat.toMetres(out[i]);
      final (cx, cy) = flat.toMetres(out[(i + 1) % out.length]);
      final u = Point(ax - bx, ay - by), v = Point(cx - bx, cy - by);
      final length = u.magnitude * v.magnitude;
      // the corner is a needle's tip, or says nothing new
      if (length < 0.05 || (u.x * v.x + u.y * v.y) / length > 0.995) {
        out.removeAt(i);
        again = true;
        break;
      }
    }
  }
  return out;
}
