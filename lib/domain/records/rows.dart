/// Putting recognised pieces of text back into the rows of a paper.
library;

import 'dart:math';

/// A piece of text: the middle of its left edge, its height and slant.
typedef Piece = ({
  String text,
  double x,
  double y,
  double height,
  double angle,
});

/// Recognition may read a table column by column, and a photo is often a
/// little turned, so the pieces are straightened first.
List<String> joinRows(List<Piece> pieces) {
  if (pieces.isEmpty) return const [];
  final angles = [for (final p in pieces) p.angle]..sort();
  final angle = angles[angles.length ~/ 2];
  final turned = [
    for (final p in pieces)
      (
        text: p.text,
        x: p.x * cos(angle) + p.y * sin(angle),
        y: p.y * cos(angle) - p.x * sin(angle),
        height: p.height,
      ),
  ]..sort((a, b) => a.y.compareTo(b.y));
  final rows = [
    [turned.first],
  ];
  for (final p in turned.skip(1)) {
    final last = rows.last;
    final y = last.fold(0.0, (s, q) => s + q.y) / last.length;
    if ((p.y - y).abs() < p.height * 0.6) {
      last.add(p);
    } else {
      rows.add([p]);
    }
  }
  return [
    for (final row in rows)
      (row..sort((a, b) => a.x.compareTo(b.x))).map((p) => p.text).join(' '),
  ];
}
