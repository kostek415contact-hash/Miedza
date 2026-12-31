import 'dart:math';

import 'cut.dart';
import 'geo.dart';
import 'shapes.dart';

/// A piece of arable ground with nothing sown on it.
class FreePatch {
  const FreePatch(this.area, this.middle);

  final int area;

  /// A point inside the patch, for its name on the map.
  final GeoPoint middle;
}

const _step = 1.5;

/// The pieces of [ground] which none of [taken] covers, one are or more each.
/// Strips narrower than a few metres are left out: borders of different maps
/// never meet exactly. Measured on a grid of points.
List<FreePatch> freeGround(Rings ground, List<Rings> taken) {
  if (ground.isEmpty) return const [];
  final flat = Flat(ground.first.first);
  final xy = [
    for (final ring in ground)
      for (final p in ring) flat.toMetres(p),
  ];
  final west = xy.map((p) => p.$1).reduce(min);
  final south = xy.map((p) => p.$2).reduce(min);
  final across = ((xy.map((p) => p.$1).reduce(max) - west) / _step).ceil();
  final up = ((xy.map((p) => p.$2).reduce(max) - south) / _step).ceil();
  GeoPoint at(int i, int j) =>
      flat.toGeo(west + (i + 0.5) * _step, south + (j + 0.5) * _step);
  final free = <(int, int)>{
    for (var i = 0; i < across; i++)
      for (var j = 0; j < up; j++)
        if (insideOutline(at(i, j), ground) &&
            !taken.any((rings) => insideOutline(at(i, j), rings)))
          (i, j),
  };
  Iterable<(int, int)> around((int, int) c) => [
    for (var i = -1; i <= 1; i++)
      for (var j = -1; j <= 1; j++) (c.$1 + i, c.$2 + j),
  ];
  // the middles of what is wide enough, then grown back to the full piece
  final core = {
    for (final c in free)
      if (around(c).every(free.contains)) c,
  };
  final patches = <FreePatch>[];
  while (core.isNotEmpty) {
    final group = [core.first];
    core.remove(group.first);
    for (var n = 0; n < group.length; n++) {
      for (final next in around(group[n])) {
        if (core.remove(next)) group.add(next);
      }
    }
    final whole = {
      for (final c in group)
        for (final near in around(c))
          if (free.contains(near)) near,
    };
    final area = (whole.length * _step * _step / 100).round();
    if (area < 1) continue;
    final mx = group.fold(0, (s, c) => s + c.$1) / group.length;
    final my = group.fold(0, (s, c) => s + c.$2) / group.length;
    double off((int, int) c) =>
        (c.$1 - mx) * (c.$1 - mx) + (c.$2 - my) * (c.$2 - my);
    final middle = group.reduce((a, b) => off(a) <= off(b) ? a : b);
    patches.add(FreePatch(area, at(middle.$1, middle.$2)));
  }
  return patches;
}

/// The same patches with [total] ares split among them as their sizes are, so
/// that the figures on the map add up to the figure of the parcel.
List<FreePatch> shareFree(List<FreePatch> patches, int total) {
  final sum = patches.fold(0, (s, p) => s + p.area);
  if (total <= 0 || sum == 0) return const [];
  final exact = [for (final p in patches) total * p.area / sum];
  final ares = [for (final x in exact) x.floor()];
  // the ares lost to rounding go where the most was cut off
  final order = [for (var i = 0; i < ares.length; i++) i]
    ..sort((a, b) => (exact[b] - ares[b]).compareTo(exact[a] - ares[a]));
  for (final i in order.take(total - ares.fold(0, (s, a) => s + a))) {
    ares[i]++;
  }
  return [
    for (var i = 0; i < patches.length; i++)
      if (ares[i] > 0) FreePatch(ares[i], patches[i].middle),
  ];
}
