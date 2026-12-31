import 'animals.dart';

/// A barn or piggery with the places the user gave it.
class Building {
  const Building({
    required this.id,
    required this.name,
    required this.species,
    this.rows = 0,
    this.perRow = 4,
    this.crates = 0,
    this.pens = 2,
    this.penSize = 4,
    this.penSizes = const {},
  });

  factory Building.fromJson(String id, Map<String, Object?> j) => Building(
    id: id,
    name: j['name'] as String? ?? '',
    species: Species.values.asNameMap()[j['species']] ?? Species.cattle,
    rows: j['rows'] as int? ?? 0,
    perRow: j['per_row'] as int? ?? 4,
    crates: j['crates'] as int? ?? 0,
    pens: j['pens'] as int? ?? 0,
    penSize: j['pen_size'] as int? ?? 4,
    penSizes: {
      for (final e in (j['pen_sizes'] as Map? ?? const {}).entries)
        int.parse('${e.key}'): e.value as int,
    },
  );

  final String id, name;
  final Species species;

  /// Tether rows, for cattle only; farrowing crates, for pigs only.
  final int rows, perRow, crates, pens, penSize;

  /// Pens which hold a different number than [penSize], by their number from 0.
  final Map<int, int> penSizes;

  Map<String, Object?> toJson() => {
    'name': name,
    'species': species.name,
    'rows': rows,
    'per_row': perRow,
    'crates': crates,
    'pens': pens,
    'pen_size': penSize,
    'pen_sizes': {for (final e in penSizes.entries) '${e.key}': e.value},
  };

  /// Every place: tether stalls "s0-1", crates "f0", pens "p0".
  List<String> get places => [
    for (var r = 0; r < rows; r++)
      for (var i = 0; i < perRow; i++) 's$r-$i',
    for (var i = 0; i < crates; i++) 'f$i',
    for (var i = 0; i < pens; i++) 'p$i',
  ];

  int capacity(String place) => place.startsWith('p')
      ? penSizes[int.parse(place.substring(1))] ?? penSize
      : 1;
}

enum HerdKind {
  cow(Species.cattle),
  heifer(Species.cattle),
  bull(Species.cattle),
  calf(Species.cattle),
  sow(Species.pigs),
  gilt(Species.pigs),
  boar(Species.pigs),
  fatteners(Species.pigs),
  weaners(Species.pigs),
  ewe(Species.sheep),
  ram(Species.sheep),
  lamb(Species.sheep),
  nanny(Species.goats),
  buck(Species.goats),
  kid(Species.goats);

  const HerdKind(this.species);

  final Species species;

  bool get group => this == fatteners || this == weaners;
  bool get breeds => const {cow, heifer, sow, gilt, ewe, nanny}.contains(this);

  /// Born here, sex not yet known from the kind.
  bool get young => this == calf || this == lamb || this == kid;

  /// Sex which the kind itself tells, null when it does not.
  bool? get female => breeds
      ? true
      : const {bull, boar, ram, buck}.contains(this)
      ? false
      : null;

  /// What a female becomes once she has given birth.
  static HerdKind mother(Species s) => switch (s) {
    Species.cattle => cow,
    Species.pigs => sow,
    Species.sheep => ewe,
    Species.goats => nanny,
  };
}

enum TagState { present, lost, ordered, fitted }

/// What is known about one animal, or a group of fattening pigs.
class Animal {
  const Animal({
    required this.id,
    required this.kind,
    this.tag = '',
    this.name = '',
    this.female,
    this.born,
    this.building = '',
    this.place = '',
    this.tagState = TagState.present,
    this.heat,
    this.bred,
    this.calved,
    this.count = 1,
    this.goneEvent = '',
    this.owner = '',
    this.toBuilding = '',
    this.toPlace = '',
  });

  factory Animal.fromJson(String id, Map<String, Object?> j) {
    DateTime? day(String key) => DateTime.tryParse(j[key] as String? ?? '');
    return Animal(
      id: id,
      kind: HerdKind.values.asNameMap()[j['kind']] ?? HerdKind.cow,
      tag: j['tag'] as String? ?? '',
      name: j['name'] as String? ?? '',
      female: j['female'] as bool?,
      born: day('born'),
      building: j['building'] as String? ?? '',
      place: j['place'] as String? ?? '',
      tagState: TagState.values.asNameMap()[j['tag_state']] ?? TagState.present,
      heat: day('heat'),
      bred: day('bred'),
      calved: day('calved'),
      count: j['count'] as int? ?? 1,
      goneEvent: j['gone_event'] as String? ?? '',
      owner: j['owner'] as String? ?? '',
      toBuilding: j['to_building'] as String? ?? '',
      toPlace: j['to_place'] as String? ?? '',
    );
  }

  final String id;
  final HerdKind kind;

  /// The ear tag; for pigs the farm's own number.
  final String tag;
  final String name;
  final bool? female;
  final DateTime? born;

  /// Empty when the animal stands nowhere yet.
  final String building, place;
  final TagState tagState;

  /// Last heat, service and calving or farrowing.
  final DateTime? heat, bred, calved;
  final int count;

  /// The register event by which it left the farm.
  final String goneEvent;

  /// Whose it is when another herd shares the building; empty for our own.
  final String owner;

  /// Where it is planned to go; empty when no move is planned.
  final String toBuilding, toPlace;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'tag': tag,
    'name': name,
    'female': female,
    'born': _day(born),
    'building': building,
    'place': place,
    'tag_state': tagState.name,
    'heat': _day(heat),
    'bred': _day(bred),
    'calved': _day(calved),
    'count': count,
    'gone_event': goneEvent,
    'owner': owner,
    'to_building': toBuilding,
    'to_place': toPlace,
  };

  Animal at(String building, String place) =>
      Animal.fromJson(id, {...toJson(), 'building': building, 'place': place});

  Animal change(Map<String, Object?> fields) =>
      Animal.fromJson(id, {...toJson(), ...fields});
}

String? _day(DateTime? d) => d?.toIso8601String().substring(0, 10);

DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// The numbers of days of breeding; typical ones, which the farm can change.
class HerdDays {
  const HerdDays({
    this.heat = 0,
    this.pregnancy = 0,
    this.dryBefore = 0,
    this.crateBefore = 0,
    this.weanAfter = 0,
    this.heatAfterWeaning = 0,
  });

  /// Zero where a species has no such day.
  static HerdDays typical(Species s) => switch (s) {
    Species.cattle => const HerdDays(heat: 21, pregnancy: 283, dryBefore: 60),
    Species.pigs => const HerdDays(
      heat: 21,
      pregnancy: 114,
      crateBefore: 7,
      weanAfter: 28,
      heatAfterWeaning: 5,
    ),
    Species.sheep => const HerdDays(heat: 17, pregnancy: 150),
    Species.goats => const HerdDays(heat: 21, pregnancy: 150, dryBefore: 60),
  };

  /// The typical ones of [s] with what [j] changes.
  factory HerdDays.of(Species s, Map<String, Object?> j) {
    final base = typical(s).toJson();
    return HerdDays.fromJson({
      for (final e in base.entries)
        e.key: e.value > 0 && j[e.key] is int && (j[e.key] as int) > 0
            ? j[e.key]
            : e.value,
    });
  }

  factory HerdDays.fromJson(Map<String, Object?> j) {
    int n(String key) => j[key] as int? ?? 0;
    return HerdDays(
      heat: n('heat'),
      pregnancy: n('pregnancy'),
      dryBefore: n('dry_before'),
      crateBefore: n('crate_before'),
      weanAfter: n('wean_after'),
      heatAfterWeaning: n('heat_after_weaning'),
    );
  }

  final int heat,
      pregnancy,
      dryBefore,
      crateBefore,
      weanAfter,
      heatAfterWeaning;

  Map<String, int> toJson() => {
    'heat': heat,
    'pregnancy': pregnancy,
    'dry_before': dryBefore,
    'crate_before': crateBefore,
    'wean_after': weanAfter,
    'heat_after_weaning': heatAfterWeaning,
  };
}

/// Text key suffix and day of what comes next for [a].
List<({String what, DateTime date})> breedingPlan(
  Animal a,
  DateTime today, [
  HerdDays? days,
]) {
  if (!a.kind.breeds || a.goneEvent.isNotEmpty) return const [];
  final d = days ?? HerdDays.typical(a.kind.species);
  final pig = a.kind.species == Species.pigs;
  ({String what, DateTime date}) on(String what, DateTime date) =>
      (what: what, date: date);
  bool ahead(({String what, DateTime date}) e) => !e.date.isBefore(today);
  if (a.bred case final bred?) {
    final birth = addDays(bred, d.pregnancy);
    return [
      ...[
        on('return', addDays(bred, d.heat)),
        // only those which have been milked are dried off
        if ((a.kind == HerdKind.cow || a.kind == HerdKind.nanny) &&
            d.dryBefore > 0)
          on('dry', addDays(birth, -d.dryBefore)),
        if (d.crateBefore > 0) on('crate', addDays(birth, -d.crateBefore)),
      ].where(ahead),
      // stays until the birth is recorded
      on(pig ? 'farrow' : 'calving', birth),
    ];
  }
  if (pig && a.calved != null) {
    final wean = addDays(a.calved!, d.weanAfter);
    final next = [
      on('wean', wean),
      on('heat', addDays(wean, d.heatAfterWeaning)),
    ].where(ahead).toList();
    if (next.isNotEmpty) return next;
  }
  if (a.heat case final heat?) {
    var next = addDays(heat, d.heat);
    while (next.isBefore(today)) {
      next = addDays(next, d.heat);
    }
    return [on('heat', next)];
  }
  return const [];
}

/// One treatment of one animal.
class Treating {
  const Treating({
    required this.id,
    required this.animal,
    required this.date,
    required this.what,
    this.drug = '',
    this.days = 1,
    this.meatDays = 0,
    this.milkHours = 0,
    this.vet = '',
    this.amount = 0,
    this.unit = 'ml',
  });

  factory Treating.fromJson(String id, Map<String, Object?> j) => Treating(
    id: id,
    animal: j['animal'] as String? ?? '',
    date: DateTime.parse(j['date'] as String),
    what: j['what'] as String? ?? '',
    drug: j['drug'] as String? ?? '',
    days: j['days'] as int? ?? 1,
    meatDays: j['meat_days'] as int? ?? 0,
    milkHours: j['milk_hours'] as int? ?? 0,
    vet: j['vet'] as String? ?? '',
    amount: (j['amount'] as num?)?.toDouble() ?? 0,
    unit: j['unit'] as String? ?? 'ml',
  );

  final String id, animal, what, drug, vet;
  final DateTime date;

  /// Days on which the drug is given; periods count from the last one.
  final int days, meatDays, milkHours;

  /// Medicine taken from the warehouse for this animal, over all the days.
  final double amount;
  final String unit;

  Map<String, Object?> toJson() => {
    'animal': animal,
    'date': _day(date),
    'what': what,
    'drug': drug,
    'days': days,
    'meat_days': meatDays,
    'milk_hours': milkHours,
    'vet': vet,
    'amount': amount,
    'unit': unit,
  };

  DateTime get lastDose => addDays(date, days - 1);

  /// The last day of the period; null when there is none.
  DateTime? get meatUntil => meatDays > 0 ? addDays(lastDose, meatDays) : null;

  /// Hours are rounded up to whole days, as the hour of the dose is not kept.
  DateTime? get milkUntil =>
      milkHours > 0 ? addDays(lastDose, (milkHours / 24).ceil()) : null;
}
