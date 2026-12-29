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
  );

  final String id, name;
  final Species species;

  /// Tether rows, for cattle only; farrowing crates, for pigs only.
  final int rows, perRow, crates, pens, penSize;

  Map<String, Object?> toJson() => {
    'name': name,
    'species': species.name,
    'rows': rows,
    'per_row': perRow,
    'crates': crates,
    'pens': pens,
    'pen_size': penSize,
  };

  /// Every place: tether stalls "s0-1", crates "f0", pens "p0".
  List<String> get places => [
    for (var r = 0; r < rows; r++)
      for (var i = 0; i < perRow; i++) 's$r-$i',
    for (var i = 0; i < crates; i++) 'f$i',
    for (var i = 0; i < pens; i++) 'p$i',
  ];

  int capacity(String place) => place.startsWith('p') ? penSize : 1;
}

enum HerdKind {
  cow,
  heifer,
  bull,
  calf,
  sow,
  gilt,
  boar,
  fatteners,
  weaners;

  Species get species => index <= calf.index ? Species.cattle : Species.pigs;
  bool get group => this == fatteners || this == weaners;
  bool get breeds =>
      this == cow || this == heifer || this == sow || this == gilt;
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
  };

  Animal at(String building, String place) =>
      Animal.fromJson(id, {...toJson(), 'building': building, 'place': place});

  Animal change(Map<String, Object?> fields) =>
      Animal.fromJson(id, {...toJson(), ...fields});
}

String? _day(DateTime? d) => d?.toIso8601String().substring(0, 10);

DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// Typical values; breeds and animals differ.
const heatCycle = 21, cowPregnancy = 283, sowPregnancy = 114;
const dryBefore = 60, crateBefore = 7, weanAfter = 28, heatAfterWeaning = 5;

/// Text key suffix and day of what comes next for [a].
List<({String what, DateTime date})> breedingPlan(Animal a, DateTime today) {
  if (!a.kind.breeds || a.goneEvent.isNotEmpty) return const [];
  final pig = a.kind.species == Species.pigs;
  ({String what, DateTime date}) on(String what, DateTime date) =>
      (what: what, date: date);
  bool ahead(({String what, DateTime date}) e) => !e.date.isBefore(today);
  if (a.bred case final bred?) {
    final birth = addDays(bred, pig ? sowPregnancy : cowPregnancy);
    return [
      ...[
        on('return', addDays(bred, heatCycle)),
        if (a.kind == HerdKind.cow) on('dry', addDays(birth, -dryBefore)),
        if (pig) on('crate', addDays(birth, -crateBefore)),
      ].where(ahead),
      // stays until the birth is recorded
      on(pig ? 'farrow' : 'calving', birth),
    ];
  }
  if (pig && a.calved != null) {
    final wean = addDays(a.calved!, weanAfter);
    final next = [
      on('wean', wean),
      on('heat', addDays(wean, heatAfterWeaning)),
    ].where(ahead).toList();
    if (next.isNotEmpty) return next;
  }
  if (a.heat case final heat?) {
    var next = addDays(heat, heatCycle);
    while (next.isBefore(today)) {
      next = addDays(next, heatCycle);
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
  );

  final String id, animal, what, drug, vet;
  final DateTime date;

  /// Days on which the drug is given; periods count from the last one.
  final int days, meatDays, milkHours;

  Map<String, Object?> toJson() => {
    'animal': animal,
    'date': _day(date),
    'what': what,
    'drug': drug,
    'days': days,
    'meat_days': meatDays,
    'milk_hours': milkHours,
    'vet': vet,
  };

  DateTime get lastDose => addDays(date, days - 1);

  /// The last day of the period; null when there is none.
  DateTime? get meatUntil => meatDays > 0 ? addDays(lastDose, meatDays) : null;

  /// Hours are rounded up to whole days, as the hour of the dose is not kept.
  DateTime? get milkUntil =>
      milkHours > 0 ? addDays(lastDose, (milkHours / 24).ceil()) : null;
}
