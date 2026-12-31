import 'export.dart';
import 'field_work.dart';

/// Uses of plant protection products other than on a field (the second and
/// third table of the annex to regulation 2023/564).
enum UseKind {
  /// Storage rooms, empty grain stores, greenhouses.
  enclosed(['m²', 'm³', 't']),

  /// Seed and other propagating material.
  seed(['kg', 't', 'seeds']);

  const UseKind(this.sizeUnits);

  /// Units of the treated object; 'seeds' is a text key.
  final List<String> sizeUnits;
}

const quantityUnits = ['l', 'kg', 'ml', 'g'];

class OtherUse {
  const OtherUse({
    required this.id,
    required this.kind,
    required this.date,
    required this.name,
    required this.quantity,
    required this.quantityUnit,
    required this.size,
    required this.sizeUnit,
    required this.place,
    this.permitNo = '',
    this.time = '',
    this.crop = '',
    this.eppo = '',
    this.bbch = '',
    this.method = '',
    this.reason = '',
  });

  factory OtherUse.fromJson(String id, Map<String, Object?> j) => OtherUse(
    id: id,
    kind: UseKind.values.byName(j['kind'] as String),
    date: DateTime.parse(j['date'] as String),
    name: j['name'] as String,
    permitNo: j['permit_no'] as String? ?? '',
    quantity: j['quantity'] as String,
    quantityUnit: j['quantity_unit'] as String,
    size: j['size'] as String,
    sizeUnit: j['size_unit'] as String,
    place: j['place'] as String,
    time: j['time'] as String? ?? '',
    crop: j['crop'] as String? ?? '',
    eppo: j['eppo'] as String? ?? '',
    bbch: j['bbch'] as String? ?? '',
    method: j['method'] as String? ?? '',
    reason: j['reason'] as String? ?? '',
  );

  final String id;
  final UseKind kind;
  final DateTime date;
  final String name, permitNo;

  /// How much of the product was used.
  final String quantity, quantityUnit;

  /// Size of the treated room or amount of the treated material.
  final String size, sizeUnit;

  /// Number of the room, or what identifies the material (e.g. a lot number).
  final String place;
  final String time, crop, eppo, bbch, method, reason;

  /// Product per one unit of [size].
  double? get rate {
    final q = positive(quantity), s = positive(size);
    return q == null || s == null ? null : q / s;
  }

  bool get incomplete => permitNo.isEmpty || (crop.isNotEmpty && eppo.isEmpty);

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'date': date.toIso8601String().substring(0, 10),
    'name': name,
    'permit_no': permitNo,
    'quantity': quantity,
    'quantity_unit': quantityUnit,
    'size': size,
    'size_unit': sizeUnit,
    'place': place,
    'time': time,
    'crop': crop,
    'eppo': eppo,
    'bbch': bbch,
    'method': method,
    'reason': reason,
  };
}

/// A number with up to four decimals and a decimal comma.
String formatRate(double value) => value
    .toStringAsFixed(4)
    .replaceFirst(RegExp(r'\.?0+$'), '')
    .replaceAll('.', ',');

/// [unit] writes the size unit the way the user reads it.
String otherUsesCsv(
  List<OtherUse> uses,
  List<String> header,
  String Function(UseKind) kind,
  String Function(String) unit,
) {
  final lines = [
    header,
    for (final u in uses)
      [
        u.date.toIso8601String().substring(0, 10),
        u.time,
        kind(u.kind),
        u.name,
        u.permitNo,
        u.quantity,
        u.quantityUnit,
        u.size,
        unit(u.sizeUnit),
        if (u.rate case final r?)
          '${formatRate(r)} ${u.quantityUnit}/${unit(u.sizeUnit)}'
        else
          '',
        u.place,
        u.crop,
        u.eppo,
        u.bbch,
        u.method,
        u.reason,
      ],
  ];
  return '\uFEFF${lines.map((l) => '${l.map(csvCell).join(';')}\r\n').join()}';
}
