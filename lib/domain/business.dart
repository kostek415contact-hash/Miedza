/// Purchases and sales, machines and notes.
library;

String _day(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime? _date(Object? v) =>
    v == null || v == '' ? null : DateTime.parse('$v');

/// What a line of an invoice is about.
enum Category {
  spray,
  fertiliser,
  seed,
  feed,
  medicine,
  fuel,
  service,
  machine,
  other;

  /// Kept in the warehouse.
  bool get stocked =>
      this == spray ||
      this == fertiliser ||
      this == seed ||
      this == feed ||
      this == medicine ||
      this == fuel;

  /// Its cost reaches a crop through what was used on it.
  bool get usedByRecords => this == spray || this == fertiliser || this == seed;
}

/// Units a quantity may be typed in.
const stockUnits = ['kg', 't', 'g', 'l', 'ml', 'pcs'];

/// The warehouse counts in kilograms, litres and pieces.
(double, String)? toBase(double quantity, String unit) => switch (unit) {
  'kg' || 'l' || 'pcs' => (quantity, unit),
  't' => (quantity * 1000, 'kg'),
  'g' => (quantity / 1000, 'kg'),
  'ml' => (quantity / 1000, 'l'),
  'm³' => (quantity * 1000, 'l'),
  _ => null,
};

/// An item is one name in one unit of one category.
typedef ItemKey = ({Category category, String name, String unit});

ItemKey itemKey(Category category, String name, String unit) =>
    (category: category, name: name.trim().toLowerCase(), unit: unit);

class Line {
  const Line({
    required this.name,
    required this.category,
    this.quantity = 0,
    this.unit = 'kg',
    this.value = 0,
    this.cropId = '',
    this.machineId = '',
  });

  factory Line.fromJson(Map<String, Object?> j) => Line(
    name: j['name'] as String,
    category: Category.values.asNameMap()[j['category']] ?? Category.other,
    quantity: (j['quantity'] as num?)?.toDouble() ?? 0,
    unit: j['unit'] as String? ?? 'kg',
    value: (j['value'] as num?)?.toDouble() ?? 0,
    cropId: j['crop_id'] as String? ?? '',
    machineId: j['machine_id'] as String? ?? '',
  );

  final String name;
  final Category category;
  final double quantity;
  final String unit;

  /// In złoty, for the whole line.
  final double value;
  final String cropId, machineId;

  Map<String, Object?> toJson() => {
    'name': name,
    'category': category.name,
    'quantity': quantity,
    'unit': unit,
    'value': value,
    'crop_id': cropId,
    'machine_id': machineId,
  };
}

enum PaperKind {
  invoice,
  receipt,

  /// Stock counted by hand; it carries no money.
  count,
}

/// An invoice, a receipt or a stock count.
class Paper {
  const Paper({
    required this.id,
    required this.kind,
    required this.date,
    required this.lines,
    this.sale = false,
    this.number = '',
    this.party = '',
    this.file = '',
    this.payBy,
  });

  factory Paper.fromJson(String id, Map<String, Object?> j) => Paper(
    id: id,
    kind: PaperKind.values.asNameMap()[j['kind']] ?? PaperKind.receipt,
    date: DateTime.parse(j['date'] as String),
    sale: j['sale'] as bool? ?? false,
    number: j['number'] as String? ?? '',
    party: j['party'] as String? ?? '',
    file: j['file'] as String? ?? '',
    payBy: DateTime.tryParse(j['payBy'] as String? ?? ''),
    lines: [
      for (final l in j['lines'] as List? ?? const [])
        Line.fromJson((l as Map).cast<String, Object?>()),
    ],
  );

  final String id;
  final PaperKind kind;
  final DateTime date;

  /// Money comes in rather than goes out.
  final bool sale;
  final String number, party;

  /// Extension of the attached picture or PDF, empty without one.
  final String file;
  final List<Line> lines;

  /// The day an unpaid purchase is to be paid by; null when paid.
  final DateTime? payBy;

  double get total => lines.fold(0, (sum, l) => sum + l.value);

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'date': _day(date),
    'sale': sale,
    'number': number,
    'party': party,
    'file': file,
    if (payBy != null) 'payBy': _day(payBy!),
    'lines': [for (final l in lines) l.toJson()],
  };
}

/// Feed taken from the warehouse.
class Feeding {
  const Feeding({
    required this.id,
    required this.date,
    required this.name,
    required this.quantity,
    this.unit = 'kg',
  });

  factory Feeding.fromJson(String id, Map<String, Object?> j) => Feeding(
    id: id,
    date: DateTime.parse(j['date'] as String),
    name: j['name'] as String? ?? '',
    quantity: (j['quantity'] as num?)?.toDouble() ?? 0,
    unit: j['unit'] as String? ?? 'kg',
  );

  final String id;
  final DateTime date;
  final String name;
  final double quantity;
  final String unit;

  Map<String, Object?> toJson() => {
    'date': _day(date),
    'name': name,
    'quantity': quantity,
    'unit': unit,
  };
}

typedef ServiceEntry = ({DateTime date, String text});

class Machine {
  const Machine({
    required this.id,
    required this.name,
    this.plate = '',
    this.inspection,
    this.insurance,
    this.service,
    this.log = const [],
  });

  factory Machine.fromJson(String id, Map<String, Object?> j) => Machine(
    id: id,
    name: j['name'] as String,
    plate: j['plate'] as String? ?? '',
    inspection: _date(j['inspection']),
    insurance: _date(j['insurance']),
    service: _date(j['service']),
    log: [
      for (final e in j['log'] as List? ?? const [])
        (
          date: DateTime.parse((e as Map)['date'] as String),
          text: '${e['text']}',
        ),
    ],
  );

  final String id;
  final String name;

  /// Registration or serial number.
  final String plate;

  /// Until when the technical inspection and the insurance are valid, and when
  /// the next service is due.
  final DateTime? inspection, insurance, service;
  final List<ServiceEntry> log;

  Map<String, Object?> toJson() => {
    'name': name,
    'plate': plate,
    'inspection': inspection == null ? null : _day(inspection!),
    'insurance': insurance == null ? null : _day(insurance!),
    'service': service == null ? null : _day(service!),
    'log': [
      for (final e in log) {'date': _day(e.date), 'text': e.text},
    ],
  };
}

/// A note typed or spoken.
class Note {
  const Note({
    required this.id,
    required this.date,
    this.text = '',
    this.cropId = '',
    this.audio = '',
  });

  factory Note.fromJson(String id, Map<String, Object?> j) => Note(
    id: id,
    date: DateTime.parse(j['date'] as String),
    text: j['text'] as String? ?? '',
    cropId: j['crop_id'] as String? ?? '',
    audio: j['audio'] as String? ?? '',
  );

  final String id;
  final DateTime date;
  final String text;
  final String cropId;

  /// Extension of the recording, empty without one.
  final String audio;

  Map<String, Object?> toJson() => {
    'date': date.toIso8601String(),
    'text': text,
    'crop_id': cropId,
    'audio': audio,
  };
}
