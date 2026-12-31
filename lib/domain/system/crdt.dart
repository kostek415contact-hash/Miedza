/// The merge rules of synchronisation. A record is never sent whole: every
/// write is a [ChangeSet] of single fields, and every device that has the same
/// change sets gets the same record, whatever order they came in.
library;

import 'dart:convert';

/// Marks a removed record. It is a field like any other.
const deletedPath = '_deleted';

/// Lists whose items are merged one by one, by the named key of an item.
const _keyed = {'crop.parts': 'parcel_id', 'treatment.products': 'name'};

/// Lists whose items are merged one by one, an item being its own key.
const _sets = {'declaration.schemes', 'machine.log'};

/// Hybrid logical clock: wall time, a counter and the device, written so that
/// comparing the texts compares the moments.
class Hlc {
  static String format(int millis, int counter, String device) =>
      '${'$millis'.padLeft(13, '0')}-'
      '${counter.toRadixString(16).padLeft(4, '0')}-$device';

  static int millis(String hlc) => int.parse(hlc.substring(0, 13));
  static int counter(String hlc) => int.parse(hlc.substring(14, 18), radix: 16);

  /// The next stamp after [last], even when the clock went back.
  static String next(String last, int now, String device) {
    if (last.isEmpty || now > millis(last)) return format(now, 0, device);
    final c = counter(last) + 1;
    return c > 0xffff
        ? format(millis(last) + 1, 0, device)
        : format(millis(last), c, device);
  }

  /// Made from data older than this way of synchronising: it loses to any
  /// real change.
  static bool isSeed(String hlc) => hlc.startsWith('0000000000000');
}

/// One field of a [ChangeSet].
class Op {
  const Op(this.value, {this.removed = false, this.base = const []});

  factory Op.fromJson(Map<String, Object?> j) => Op(
    j['v'],
    removed: j['x'] == 1,
    base: (j['b'] as List? ?? const []).cast<String>(),
  );

  final Object? value;
  final bool removed;

  /// The stamps this change replaces: what its device had seen.
  final List<String> base;

  Map<String, Object?> toJson() => {
    if (removed) 'x': 1 else 'v': value,
    if (base.isNotEmpty) 'b': base,
  };
}

/// One write of one record.
class ChangeSet {
  const ChangeSet({
    required this.cid,
    required this.kind,
    required this.rid,
    required this.hlc,
    required this.device,
    required this.ops,
  });

  factory ChangeSet.fromJson(Map<String, Object?> j) => ChangeSet(
    cid: j['cid'] as String,
    kind: j['kind'] as String,
    rid: j['rid'] as String,
    hlc: j['hlc'] as String,
    device: j['device'] as String,
    ops: {
      for (final e in (j['ops'] as Map).entries)
        e.key as String: Op.fromJson((e.value as Map).cast<String, Object?>()),
    },
  );

  final String cid, kind, rid, hlc, device;
  final Map<String, Op> ops;

  Map<String, Object?> toJson() => {
    'cid': cid,
    'kind': kind,
    'rid': rid,
    'hlc': hlc,
    'device': device,
    'ops': {for (final e in ops.entries) e.key: e.value.toJson()},
  };
}

/// One value a field was given.
class Version {
  const Version(this.hlc, this.device, this.value, {required this.removed});

  final String hlc, device;
  final Object? value;
  final bool removed;

  String get canonical => removed ? '' : canonicalJson(value);
}

/// A field given different values by devices that had not seen each other.
class Conflict {
  const Conflict(this.kind, this.rid, this.path, this.versions);

  final String kind, rid, path;

  /// The one in force comes first.
  final List<Version> versions;

  String get key => '$kind|$rid|$path|${versions.map((v) => v.hlc).join(',')}';
}

/// What the change sets of one record add up to.
class Merged {
  const Merged(this.data, this.deleted, this.heads, this.conflicts);

  final Map<String, Object?> data;
  final bool deleted;

  /// By field: the stamps nothing has replaced yet.
  final Map<String, List<String>> heads;
  final List<Conflict> conflicts;
}

/// Equal values give equal texts, whatever the order of the keys.
String canonicalJson(Object? v) => jsonEncode(_sorted(v));

Object? _sorted(Object? v) => v is Map
    ? {for (final k in v.keys.cast<String>().toList()..sort()) k: _sorted(v[k])}
    : v is List
    ? [for (final x in v) _sorted(x)]
    : v;

/// A record as single fields; a list merged by items becomes `list~key`.
Map<String, Object?> flatten(String kind, Map<String, Object?> data) {
  final flat = <String, Object?>{};
  for (final MapEntry(:key, :value) in data.entries) {
    final name = '$kind.$key';
    if (value is List && (_keyed.containsKey(name) || _sets.contains(name))) {
      flat[key] = const [];
      final seen = <String, int>{};
      for (final item in value) {
        final by = _keyed[name];
        var id = by != null && item is Map
            ? '${item[by]}'
            : canonicalJson(item);
        // the same item twice stays twice
        final n = seen[id] = (seen[id] ?? 0) + 1;
        if (n > 1) id = '$id#$n';
        flat['$key~$id'] = item;
      }
    } else {
      flat[key] = value;
    }
  }
  return flat;
}

/// Joins the change sets of one record.
Merged merge(String kind, String rid, Iterable<ChangeSet> changes) {
  final sorted = changes.toList()
    ..sort((a, b) {
      final c = a.hlc.compareTo(b.hlc);
      return c != 0 ? c : a.cid.compareTo(b.cid);
    });
  final byPath = <String, List<(ChangeSet, Op)>>{};
  // items keep the order in which they first appeared
  final order = <String, int>{};
  for (final change in sorted) {
    for (final MapEntry(key: path, value: op) in change.ops.entries) {
      byPath.putIfAbsent(path, () => []).add((change, op));
      order.putIfAbsent(path, () => order.length);
    }
  }
  final heads = <String, List<String>>{};
  final winners = <String, (ChangeSet, Op)>{};
  final conflicts = <Conflict>[];
  for (final MapEntry(key: path, value: all) in byPath.entries) {
    final real = all.where((x) => !Hlc.isSeed(x.$1.hlc)).toList();
    final list = real.isEmpty ? all : real;
    // a removal brought over from an older version names its own stamp as seen;
    // no change replaces itself
    final replaced = {
      for (final (change, op) in list)
        for (final b in op.base)
          if (b != change.hlc) b,
    };
    final open = list.where((x) => !replaced.contains(x.$1.hlc)).toList();
    heads[path] = [for (final x in open) x.$1.hlc];
    winners[path] = open.last;
    if (path == deletedPath || open.length < 2) continue;
    final versions = [
      for (final (c, op) in open.reversed)
        Version(c.hlc, c.device, op.value, removed: op.removed),
    ];
    if ({for (final v in versions) v.canonical}.length > 1) {
      conflicts.add(Conflict(kind, rid, path, versions));
    }
  }

  // a removal holds only when it had seen every value: an edit made elsewhere
  // without knowing about it keeps the record
  var deleted = false;
  final removal = winners[deletedPath];
  if (removal != null && removal.$2.value == true) {
    final seen = removal.$2.base.toSet();
    deleted = !heads.entries.any(
      (e) =>
          e.key != deletedPath &&
          e.value.any((h) => !Hlc.isSeed(h) && !seen.contains(h)),
    );
  }

  final data = <String, Object?>{};
  final paths = byPath.keys.toList()
    ..sort((a, b) => order[a]!.compareTo(order[b]!));
  for (final path in paths) {
    final op = winners[path]!.$2;
    if (path == deletedPath || op.removed) continue;
    final at = path.indexOf('~');
    if (at < 0) {
      // the marker of a list must not empty the items already put in
      final v = op.value;
      data.putIfAbsent(path, () => v is List ? [...v] : v);
      if (v is! List) data[path] = v;
    } else {
      final list = data.putIfAbsent(path.substring(0, at), () => <Object?>[]);
      if (list is List) list.add(op.value);
    }
  }
  return Merged(data, deleted, heads, conflicts);
}
