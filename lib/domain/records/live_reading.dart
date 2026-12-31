/// Joins the readings of successive camera frames into one paper. A frame sees
/// only a part and sometimes gets it wrong, so lines are matched in order and
/// the majority decides what they say.
library;

import 'dart:math';

import 'reading.dart';

class LiveLine {
  LiveLine(ReadLine first) : readings = [first];
  final List<ReadLine> readings;

  int get seen => readings.length;

  static String _numbers(ReadLine l) => '${l.quantity} ${l.value}';

  ReadLine get best {
    final numbers = _common(readings.map(_numbers));
    final chosen = readings.firstWhere((r) => _numbers(r) == numbers);
    return (
      name: _words(readings.map((r) => r.name)),
      unit: _common(readings.map((r) => r.unit)),
      quantity: chosen.quantity,
      value: chosen.value,
    );
  }

  /// The same numbers three times.
  bool get sure {
    final numbers = _numbers(best);
    return readings.where((r) => _numbers(r) == numbers).length >= 3;
  }
}

/// The most frequent, and of equals the longer (less cut off).
String _common(Iterable<String> values) {
  final count = <String, int>{};
  for (final v in values) {
    count.update(v, (n) => n + 1, ifAbsent: () => 1);
  }
  return count.entries.reduce((a, b) {
    if (a.value != b.value) return b.value > a.value ? b : a;
    return b.key.length > a.key.length ? b : a;
  }).key;
}

/// A name built word by word: each reading spoils different letters.
String _words(Iterable<String> names) {
  final split = [for (final n in names) n.split(' ')];
  final length = int.parse(_common(split.map((w) => '${w.length}')));
  return [
    for (var i = 0; i < length; i++)
      _common([
        for (final w in split)
          if (w.length == length) w[i],
      ]),
  ].join(' ');
}

/// Likeness of two names from 0 to 1 (shared pairs of letters).
double likeness(String a, String b) {
  Set<String> pairs(String s) {
    final t = s.toLowerCase().replaceAll(RegExp(r'\s+'), '');
    return {for (var i = 0; i + 1 < t.length; i++) t.substring(i, i + 2)};
  }

  final x = pairs(a), y = pairs(b);
  if (x.isEmpty || y.isEmpty) return a == b ? 1 : 0;
  return 2 * x.intersection(y).length / (x.length + y.length);
}

double _match(ReadLine a, ReadLine b) {
  final name = likeness(a.name, b.name);
  final qty = a.quantity == b.quantity, value = a.value == b.value;
  if (qty && value && name >= 0.3) return 2 + name;
  if ((qty || value) && name >= 0.6) return 1 + name;
  return name >= 0.85 ? name : 0;
}

class LiveReading {
  final _lines = <LiveLine>[];
  final _totals = <double, int>{};
  final _others = <String, Reading>{};

  /// Lines seen at least twice; a single reading is usually a mistake.
  List<LiveLine> get lines => [
    for (final l in _lines)
      if (l.seen > 1) l,
  ];

  double? get total => _totals.isEmpty
      ? null
      : _totals.entries.reduce((a, b) => b.value > a.value ? b : a).key;

  double get sum => lines.fold(0, (s, l) => s + l.best.value);

  bool get complete {
    final t = total;
    return t != null && lines.isNotEmpty && (sum - t).abs() < 0.005;
  }

  Reading get reading => Reading(
    date: _others['date']?.date,
    number: _others['number']?.number ?? '',
    party: _others['party']?.party ?? '',
    total: total,
    lines: [for (final l in lines) l.best],
  );

  void add(Reading frame) {
    final t = frame.total;
    if (t != null) _totals.update(t, (n) => n + 1, ifAbsent: () => 1);
    if (frame.date != null) _others['date'] = frame;
    if (frame.number.isNotEmpty) _others['number'] = frame;
    if (frame.party.isNotEmpty) _others['party'] = frame;
    if (frame.lines.isEmpty) return;

    // two sequences matched in order, so that two equal lines stay two
    final old = [for (final l in _lines) l.best];
    final n = old.length, m = frame.lines.length;
    final score = List.generate(n + 1, (_) => List.filled(m + 1, 0.0));
    for (var i = n - 1; i >= 0; i--) {
      for (var j = m - 1; j >= 0; j--) {
        final same = _match(old[i], frame.lines[j]);
        score[i][j] = [
          score[i + 1][j],
          score[i][j + 1],
          if (same > 0) same + score[i + 1][j + 1],
        ].reduce(max);
      }
    }
    final merged = <LiveLine>[];
    final fresh = <LiveLine>[];
    var i = 0, j = 0;
    while (i < n && j < m) {
      final same = _match(old[i], frame.lines[j]);
      if (same > 0 && score[i][j] == same + score[i + 1][j + 1]) {
        merged.addAll(fresh);
        fresh.clear();
        merged.add(_lines[i++]..readings.add(frame.lines[j++]));
      } else if (score[i][j] == score[i + 1][j]) {
        merged.add(_lines[i++]);
      } else {
        fresh.add(LiveLine(frame.lines[j++]));
      }
    }
    fresh.addAll(frame.lines.skip(j).map(LiveLine.new));
    merged
      ..addAll(fresh)
      ..addAll(_lines.skip(i));
    _lines
      ..clear()
      ..addAll(merged);
  }
}
