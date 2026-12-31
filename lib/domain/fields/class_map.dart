/// Turns the picture of the class borders, which the land register gives, into
/// shapes of the app's own.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'class_words.dart';
import 'geo.dart';
import 'models.dart';

/// A field of one land class on a parcel, as it is kept.
class ClassShape {
  const ClassShape(this.name, this.area, this.rings);

  /// Empty when nobody has said which class it is.
  final String name;
  final Ares area;
  final List<List<GeoPoint>> rings;

  ClassShape named(String name) => ClassShape(name, area, rings);
}

String classMapText(List<ClassShape> shapes) => shapes.isEmpty
    ? ''
    : jsonEncode([
        for (final s in shapes)
          {'c': s.name, 'a': s.area, 'w': outlineText(s.rings)},
      ]);

List<ClassShape> readClassMap(String text) {
  if (text.isEmpty) return const [];
  try {
    return [
      for (final j in jsonDecode(text) as List)
        ClassShape(
          (j as Map)['c'] as String,
          j['a'] as int,
          parseOutline(j['w'] as String),
        ),
    ];
  } on Object {
    // written by another version
    return const [];
  }
}

/// [old] with its unnamed fields named as a [fresh] reading has them there.
/// Names already given, by hand or by an earlier reading, are kept.
List<ClassShape> fillNames(List<ClassShape> old, List<ClassShape> fresh) => [
  for (final s in old)
    s.name.isNotEmpty ? s : s.named(_nameOver(s.rings, fresh)),
];

/// The name which most of the ground of [rings] has in [shapes].
String _nameOver(List<List<GeoPoint>> rings, List<ClassShape> shapes) {
  final points = [for (final r in rings) ...r];
  if (points.isEmpty) return '';
  final west = points.map((p) => p.lon).reduce(min);
  final east = points.map((p) => p.lon).reduce(max);
  final south = points.map((p) => p.lat).reduce(min);
  final north = points.map((p) => p.lat).reduce(max);
  final votes = <String, int>{};
  const grid = 24;
  for (var i = 0; i < grid; i++) {
    for (var j = 0; j < grid; j++) {
      final at = (
        lon: west + (east - west) * (i + 0.5) / grid,
        lat: south + (north - south) * (j + 0.5) / grid,
      );
      if (!insideOutline(at, rings)) continue;
      final name =
          shapes.where((s) => insideOutline(at, s.rings)).firstOrNull?.name ??
          '';
      votes[name] = (votes[name] ?? 0) + 1;
    }
  }
  if (votes.isEmpty) return '';
  return votes.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}

/// The pieces with [area] of the parcel shared out by their size, so that they
/// add up to it to the are. The biggest come first.
List<ClassShape> shapesOf(List<ClassPiece> pieces, Ares area) {
  final whole = pieces.fold(0, (sum, p) => sum + p.pixels);
  final sorted = [...pieces]..sort((a, b) => b.pixels.compareTo(a.pixels));
  var passed = 0, given = 0;
  return [
    for (final p in sorted)
      ClassShape(p.name, () {
        passed += p.pixels;
        final upTo = (area * passed / whole).round();
        final own = upTo - given;
        given = upTo;
        return own;
      }(), p.rings),
  ];
}

/// The classes to choose from, those the register gives for the parcel first.
List<String> classChoices(String register) => {
  for (final item in register.split(RegExp(r'[,;|\n]')))
    if (item.trim().isNotEmpty) item.trim().split('/').last,
  'RI',
  'RII',
  'RIIIa',
  'RIIIb',
  'RIVa',
  'RIVb',
  'RV',
  'RVI',
  'RVIz',
  for (final use in ['Ł', 'Ps'])
    for (final number in ['I', 'II', 'III', 'IV', 'V', 'VI', 'VIz'])
      '$use$number',
  for (final number in ['I', 'II', 'III', 'IV', 'V', 'VI']) 'Ls$number',
  'Ls',
  'Lz',
  'Lzr',
  'Br',
  'Wsr',
  'W',
  'N',
}.toList();

/// The part of the earth a picture shows.
typedef GeoBox = ({double west, double south, double east, double north});

/// One piece of a parcel closed in by the lines of the picture.
class ClassPiece {
  const ClassPiece(this.rings, this.pixels, this.middle, [this.name = '']);

  /// The class written on the picture there, empty when none could be read.
  final String name;

  final List<List<GeoPoint>> rings;

  /// How much of the parcel it takes, for sharing the area out.
  final int pixels;

  /// The point deepest inside, to ask the register about.
  final GeoPoint middle;
}

/// How far the drawn pixels are widened to close the gaps of the dashed lines.
const _close = 4;

/// The names as the service writes them, cut from its pictures. A name is
/// drawn a little differently from place to place, hence several of one.
const _words = [
  (
    'RV',
    [
      '#########...###',
      '#########...###',
      '##############.',
      '##############.',
      '##############.',
      '########.####..',
      '###.#########..',
      '###...#######..',
      '...............',
    ],
  ),
  (
    'RV',
    [
      '.########...###.',
      '#########..####.',
      '##########.####.',
      '##############..',
      '##############..',
      '#######.######..',
      '#############...',
      '###.#########...',
      '###..#######....',
    ],
  ),
  (
    'RIVa',
    [
      '.###########..###......',
      '.###########..###......',
      '.####################..',
      '.#####################.',
      '.#####################.',
      '.#####################.',
      '.#########.###########.',
      '.###.#####.####.#######',
      '.###..####..##....#####',
    ],
  ),
  (
    'RIVa',
    [
      '#######.####...###.....',
      '#############.###......',
      '#############.#######..',
      '######################.',
      '######################.',
      '######################.',
      '.###.#################.',
      '.###.######.###.######.',
      '.###..#####.###..#####.',
    ],
  ),
  (
    'RIVb',
    [
      '......................',
      '############..#####...',
      '#############.######..',
      '#####################.',
      '######################',
      '######################',
      '######################',
      '####.#####.####.######',
      '####.#####..###.#####.',
    ],
  ),
  (
    'RIVb',
    [
      '.......####...####....',
      '#####..#####.#####....',
      '############.########.',
      '######################',
      '######################',
      '######################',
      '######################',
      '###############.######',
      '###.######.####.#####.',
      '###..#####.####.#.....',
    ],
  ),
];

/// The names written on the picture, each with the pixel in its middle. [ink]
/// holds how solid every pixel is drawn.
List<(String, Point<int>)> readNames(Uint8List ink, int width, int height) {
  // sums of drawn pixels, to skip the places which hold too little or too much
  final sums = Int32List((width + 1) * (height + 1));
  for (var y = 0; y < height; y++) {
    var row = 0;
    for (var x = 0; x < width; x++) {
      if (ink[y * width + x] > _solid) row++;
      sums[(y + 1) * (width + 1) + x + 1] = sums[y * (width + 1) + x + 1] + row;
    }
  }
  final found = <(double, String, Rectangle<int>)>[];
  for (final (learnt, (name, rows)) in [
    for (final word in _words) (true, word),
    for (final word in drawnWords) (false, word),
  ]) {
    final w = rows.first.length, h = rows.length;
    final marks = [
      for (var y = 0; y < h; y++)
        for (var x = 0; x < w; x++)
          if (rows[y][x] == '#') y * width + x,
    ];
    final n = marks.length;
    for (var y = 0; y + h <= height; y++) {
      for (var x = 0; x + w <= width; x++) {
        final top = y * (width + 1), bottom = (y + h) * (width + 1);
        final there =
            sums[bottom + x + w] -
            sums[bottom + x] -
            sums[top + x + w] +
            sums[top + x];
        if (there < n * 0.8 || there > n * 1.25) continue;
        var same = 0;
        for (final m in marks) {
          if (ink[y * width + x + m] > _solid) same++;
        }
        if (2 * same / (n + there) >= 0.8) {
          // of two names on one place the longer one explains more
          var rank = same - 2.0 * (n + there - 2 * same);
          // a picture of the service itself counts for more than a drawn one,
          // which may fit a short name crossed by a line
          if (learnt) rank += 20;
          found.add((rank, name, Rectangle(x, y, w, h)));
        }
      }
    }
  }
  found.sort((a, b) => b.$1.compareTo(a.$1));
  final taken = <Rectangle<int>>[];
  return [
    for (final (_, name, at) in found)
      if (!taken.any(at.intersects))
        if (_take(taken, at))
          (name, Point(at.left + at.width ~/ 2, at.top + at.height ~/ 2)),
  ];
}

bool _take(List<Rectangle<int>> taken, Rectangle<int> at) {
  taken.add(at);
  return true;
}

/// How solid a pixel of a letter is, out of 255.
const _solid = 100;

/// The pieces the lines of the picture cut [parcel] into. Together they fill
/// the parcel: the lines and the names go to the piece nearest to them. Specks
/// below [least] pixels are no pieces. The lines are followed over the whole
/// picture, as the name of a field may stand outside the parcel.
List<ClassPiece> splitByLines(
  Uint8List ink,
  int width,
  int height,
  GeoBox box,
  List<List<GeoPoint>> parcel, {
  int least = 400,
}) {
  GeoPoint at(num x, num y) => (
    lat: box.north - y / height * (box.north - box.south),
    lon: box.west + x / width * (box.east - box.west),
  );
  final inside = _fill(parcel, width, height, box);

  // 0 free, -1 wall, above 0 the number of a piece
  final piece = Int32List(width * height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      // the faintest edges of the lines would widen them
      if (ink[y * width + x] <= 40) continue;
      for (var dy = -_close; dy <= _close; dy++) {
        for (var dx = -_close; dx <= _close; dx++) {
          if (dx * dx + dy * dy > _close * _close + 1) continue;
          final u = x + dx, v = y + dy;
          if (u >= 0 && v >= 0 && u < width && v < height) {
            piece[v * width + u] = -1;
          }
        }
      }
    }
  }

  Iterable<int> beside(int i) sync* {
    final x = i % width;
    if (x > 0) yield i - 1;
    if (x < width - 1) yield i + 1;
    if (i >= width) yield i - width;
    if (i < piece.length - width) yield i + width;
  }

  // the fields of the whole picture
  var fields = 0;
  final field = Int32List(piece.length);
  for (var start = 0; start < piece.length; start++) {
    if (piece[start] != 0 || field[start] != 0) continue;
    final part = [start];
    field[start] = ++fields;
    for (var head = 0; head < part.length; head++) {
      for (final j in beside(part[head])) {
        if (piece[j] == 0 && field[j] == 0) {
          field[j] = fields;
          part.add(j);
        }
      }
    }
  }
  final names = <int, String>{};
  for (final (name, at) in readNames(ink, width, height)) {
    // the field around the name is the one most met beside it
    final met = <int, int>{};
    for (var dy = -12; dy <= 12; dy++) {
      for (var dx = -20; dx <= 20; dx++) {
        final x = at.x + dx, y = at.y + dy;
        if (x < 0 || y < 0 || x >= width || y >= height) continue;
        final f = field[y * width + x];
        if (f != 0) met[f] = (met[f] ?? 0) + 1;
      }
    }
    if (met.isEmpty) continue;
    final most = met.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    names[most] = name;
  }

  var count = 0;
  final found = <List<int>>[];
  final foundNames = <String>[];
  final onParcel = <int, List<int>>{};
  for (var i = 0; i < piece.length; i++) {
    if (inside[i] == 1 && field[i] != 0) {
      onParcel.putIfAbsent(field[i], () => []).add(i);
    }
  }
  for (final MapEntry(key: f, value: part) in onParcel.entries) {
    // too small to be a class of its own
    if (part.length < least) continue;
    count++;
    for (final i in part) {
      piece[i] = count;
    }
    found.add(part);
    foundNames.add(names[f] ?? '');
  }
  // what stays free off the kept fields is for the neighbours to take
  for (var i = 0; i < piece.length; i++) {
    if (inside[i] == 1 && piece[i] == 0) piece[i] = -1;
  }
  if (found.isEmpty) return const [];

  // the deepest point: the last one reached going inwards from the rim
  final middles = <int>[];
  for (var n = 1; n <= found.length; n++) {
    final part = found[n - 1];
    final seen = <int>{};
    var rim = [
      for (final i in part)
        if (beside(i).any((j) => piece[j] != n)) i,
    ];
    seen.addAll(rim);
    var last = rim.isEmpty ? [part.first] : rim;
    while (rim.isNotEmpty) {
      last = rim;
      rim = [
        for (final i in rim)
          for (final j in beside(i))
            if (piece[j] == n && seen.add(j)) j,
      ];
    }
    middles.add(last[last.length ~/ 2]);
  }

  // the pieces grow over the lines until the parcel is full
  final grown = [for (final part in found) ...part];
  for (var head = 0; head < grown.length; head++) {
    final i = grown[head];
    for (final j in beside(i)) {
      if (inside[j] == 1 && piece[j] <= 0) {
        piece[j] = piece[i];
        grown.add(j);
      }
    }
  }
  final pixels = List.filled(found.length + 1, 0);
  for (final i in grown) {
    pixels[piece[i]]++;
  }

  return [
    for (var n = 1; n <= found.length; n++)
      ClassPiece(
        [
          for (final loop in _loops(piece, width, height, n))
            if (_thin(loop, 1.5) case final ring when ring.length >= 3)
              [for (final p in ring) at(p.x, p.y)],
        ],
        pixels[n],
        at(middles[n - 1] % width + 0.5, middles[n - 1] ~/ width + 0.5),
        foundNames[n - 1],
      ),
  ];
}

/// The pixels whose middle lies inside the rings.
Uint8List _fill(List<List<GeoPoint>> rings, int width, int height, GeoBox box) {
  final out = Uint8List(width * height);
  final flat = [
    for (final ring in rings)
      [
        for (final p in ring)
          Point(
            (p.lon - box.west) / (box.east - box.west) * width,
            (box.north - p.lat) / (box.north - box.south) * height,
          ),
      ],
  ];
  for (var y = 0; y < height; y++) {
    final line = y + 0.5;
    final crossings = <double>[];
    for (final ring in flat) {
      for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
        final a = ring[i], b = ring[j];
        if ((a.y > line) != (b.y > line)) {
          crossings.add(a.x + (b.x - a.x) * (line - a.y) / (b.y - a.y));
        }
      }
    }
    crossings.sort();
    for (var i = 0; i + 1 < crossings.length; i += 2) {
      final from = max(0, (crossings[i] - 0.5).ceil());
      final to = min(width - 1, (crossings[i + 1] - 0.5).floor());
      if (from <= to) out.fillRange(y * width + from, y * width + to + 1, 1);
    }
  }
  return out;
}

/// The edges between piece [n] and the rest, followed round along the corners
/// of the pixels, so that neighbours share them exactly.
Iterable<List<Point<double>>> _loops(
  Int32List piece,
  int width,
  int height,
  int n,
) sync* {
  final stride = width + 1;
  final next = <int, List<int>>{};
  bool other(int x, int y) =>
      x < 0 || y < 0 || x >= width || y >= height || piece[y * width + x] != n;
  void edge(int fromX, int fromY, int toX, int toY) => next
      .putIfAbsent(fromY * stride + fromX, () => [])
      .add(toY * stride + toX);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (piece[y * width + x] != n) continue;
      if (other(x, y - 1)) edge(x, y, x + 1, y);
      if (other(x + 1, y)) edge(x + 1, y, x + 1, y + 1);
      if (other(x, y + 1)) edge(x + 1, y + 1, x, y + 1);
      if (other(x - 1, y)) edge(x, y + 1, x, y);
    }
  }
  while (next.isNotEmpty) {
    final start = next.keys.first;
    var at = start;
    final loop = <Point<double>>[];
    do {
      loop.add(Point((at % stride).toDouble(), (at ~/ stride).toDouble()));
      final ways = next[at]!;
      final to = ways.removeLast();
      if (ways.isEmpty) next.remove(at);
      at = to;
    } while (at != start);
    yield loop;
  }
}

/// Leaves out the corners within [within] pixels of a straight line.
List<Point<double>> _thin(List<Point<double>> ring, double within) {
  var far = 0;
  for (var i = 1; i < ring.length; i++) {
    if (ring[i].distanceTo(ring[0]) > ring[far].distanceTo(ring[0])) far = i;
  }
  final closed = [...ring, ring.first];
  final keep = {0, far};
  final spans = [(0, far), (far, ring.length)];
  while (spans.isNotEmpty) {
    final (from, to) = spans.removeLast();
    final a = closed[from], d = closed[to] - a;
    final length = d.x * d.x + d.y * d.y;
    var worst = from;
    var distance = within;
    for (var i = from + 1; i < to; i++) {
      final p = closed[i] - a;
      final t = length == 0
          ? 0.0
          : ((p.x * d.x + p.y * d.y) / length).clamp(0.0, 1.0);
      final off = p.distanceTo(Point(d.x * t, d.y * t));
      if (off > distance) (worst, distance) = (i, off);
    }
    if (worst != from) {
      keep.add(worst);
      spans
        ..add((from, worst))
        ..add((worst, to));
    }
  }
  return [
    for (var i = 0; i < ring.length; i++)
      if (keep.contains(i)) ring[i],
  ];
}
