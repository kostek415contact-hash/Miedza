/// Cattle and pigs, and what has to be reported to IRZplus. The register is
/// built from the events: nothing else is stored.
library;

enum Species {
  cattle,
  pigs,
  sheep,
  goats;

  /// Sheep and goats follow the same rules of the register.
  bool get small => this == sheep || this == goats;
}

/// [opening] is what the herd held when the register was started here; it is
/// already known to ARiMR. [census] is the pig count made twice a year.
enum AnimalKind {
  opening,
  birth,
  arrival,
  sale,
  death,
  slaughter,
  census;

  bool get adds => this == opening || this == birth || this == arrival;
  bool get removes => this == sale || this == death || this == slaughter;
}

class AnimalEvent {
  const AnimalEvent({
    required this.id,
    required this.species,
    required this.kind,
    required this.date,
    this.tag = '',
    this.count = 1,
    this.female,
    this.mother = '',
    this.note = '',
    this.restricted = false,
    this.welfare = false,
    this.reported,
    this.owner = '',
  });

  factory AnimalEvent.fromJson(String id, Map<String, Object?> j) =>
      AnimalEvent(
        id: id,
        species: Species.values.asNameMap()[j['species']] ?? Species.cattle,
        kind: AnimalKind.values.asNameMap()[j['kind']] ?? AnimalKind.opening,
        date: DateTime.parse(j['date'] as String),
        tag: j['tag'] as String? ?? '',
        count: j['count'] as int? ?? 1,
        female: j['female'] as bool?,
        mother: j['mother'] as String? ?? '',
        note: j['note'] as String? ?? '',
        restricted: j['restricted'] as bool? ?? false,
        welfare: j['welfare'] as bool? ?? false,
        reported: DateTime.tryParse(j['reported'] as String? ?? ''),
        owner: j['owner'] as String? ?? '',
      );

  final String id;
  final Species species;
  final AnimalKind kind;
  final DateTime date;

  /// The ear tag of a head of cattle.
  final String tag;

  /// Heads of pigs.
  final int count;
  final bool? female;
  final String mother;

  /// The other holding, or anything else.
  final String note;

  /// Pigs kept in an ASF restricted zone.
  final bool restricted;

  /// The mother of a lamb or kid is covered by the welfare or aid payment.
  final bool welfare;

  /// When the farmer marked it as sent to IRZplus.
  final DateTime? reported;

  /// The owner of the herd when it is not our own.
  final String owner;

  AnimalEvent markReported(DateTime? when) => AnimalEvent(
    id: id,
    species: species,
    kind: kind,
    date: date,
    tag: tag,
    count: count,
    female: female,
    mother: mother,
    note: note,
    restricted: restricted,
    welfare: welfare,
    reported: when,
    owner: owner,
  );

  Map<String, Object?> toJson() => {
    'species': species.name,
    'kind': kind.name,
    'date': _day(date),
    'tag': tag,
    'count': count,
    'female': female,
    'mother': mother,
    'note': note,
    'restricted': restricted,
    'welfare': welfare,
    'reported': reported == null ? null : _day(reported!),
    'owner': owner,
  };

  /// The last day for the report, or null when there is nothing to send.
  /// Seven days; a calf from birth; piglets 37 days (and before they leave);
  /// two days for pigs in a restricted zone, except births. A lamb or kid born
  /// here has 180 days, 30 with the welfare payment; in both cases it has to be
  /// reported before it leaves the holding, which the app cannot know ahead.
  DateTime? get reportBy {
    if (kind == AnimalKind.opening) return null;
    final days = switch ((species, kind)) {
      (Species.pigs, AnimalKind.birth) => 37,
      (Species.sheep || Species.goats, AnimalKind.birth) => welfare ? 30 : 180,
      (Species.pigs, AnimalKind.census) => 7,
      (Species.pigs, _) when restricted => 2,
      _ => 7,
    };
    return workingDay(DateTime(date.year, date.month, date.day + days));
  }
}

String _day(DateTime d) => d.toIso8601String().substring(0, 10);

/// Easter Sunday (the anonymous Gregorian computation).
DateTime easter(int year) {
  final a = year % 19, b = year ~/ 100, c = year % 100;
  final h = (19 * a + b - b ~/ 4 - (b - (b + 8) ~/ 25 + 1) ~/ 3 + 15) % 30;
  final l = (32 + 2 * (b % 4) + 2 * (c ~/ 4) - h - c % 4) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final n = h + l - 7 * m + 114;
  return DateTime(year, n ~/ 31, n % 31 + 1);
}

bool _holiday(DateTime d) {
  const fixed = {101, 106, 501, 503, 815, 1101, 1111, 1224, 1225, 1226};
  if (fixed.contains(d.month * 100 + d.day)) return true;
  final e = easter(d.year);
  return [0, 1, 49, 60].any((n) => DateTime(e.year, e.month, e.day + n) == d);
}

/// A term ending on a free day moves to the next working one.
DateTime workingDay(DateTime d) {
  var day = d;
  while (day.weekday > DateTime.friday || _holiday(day)) {
    day = DateTime(day.year, day.month, day.day + 1);
  }
  return day;
}

/// Oldest first; on one day what arrives counts before what leaves.
List<AnimalEvent> inOrder(Iterable<AnimalEvent> events) =>
    [...events]..sort((a, b) {
      final d = a.date.compareTo(b.date);
      return d != 0 ? d : (a.kind.removes ? 1 : 0) - (b.kind.removes ? 1 : 0);
    });

/// Cattle now on the farm: ear tag to the event that brought the animal in.
Map<String, AnimalEvent> cattlePresent(Iterable<AnimalEvent> events) {
  final out = <String, AnimalEvent>{};
  for (final e in inOrder(events)) {
    if (e.species != Species.cattle) continue;
    if (e.kind.adds) out[e.tag] = e;
    if (e.kind.removes) out.remove(e.tag);
  }
  return out;
}

/// Heads of [species] now, for those counted by number. A census sets it.
int headsPresent(Iterable<AnimalEvent> events, Species species) {
  var total = 0;
  for (final e in inOrder(events)) {
    if (e.species != species) continue;
    if (e.kind == AnimalKind.census) total = e.count;
    if (e.kind.adds) total += e.count;
    if (e.kind.removes) total -= e.count;
  }
  return total;
}

int pigsPresent(Iterable<AnimalEvent> events) =>
    headsPresent(events, Species.pigs);

/// The days by which the pig census of [year] has to be made and is not yet.
List<DateTime> censusDue(Iterable<AnimalEvent> events, int year) {
  if (pigsPresent(events) <= 0) return const [];
  final made = [
    for (final e in events)
      if (e.species == Species.pigs &&
          e.kind == AnimalKind.census &&
          e.date.year == year)
        e.date.month <= 6 ? 1 : 2,
  ];
  return [
    if (!made.contains(1)) DateTime(year, 6, 30),
    if (!made.contains(2)) DateTime(year, 12, 31),
  ];
}

/// An ear tag as written in the register: no spaces, capital letters.
String cleanTag(String s) => s.replaceAll(RegExp(r'\s'), '').toUpperCase();

/// Polish tags are PL and 12 digits; other countries differ.
bool tagLooksRight(String tag) => tag.startsWith('PL')
    ? RegExp(r'^PL\d{12}$').hasMatch(tag)
    : RegExp(r'^[A-Z]{2}[A-Z0-9]{5,13}$').hasMatch(tag);
