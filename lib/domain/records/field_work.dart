import 'export.dart';
import '../fields/models.dart';

/// What the dose and the nitrogen content of a fertiliser are counted in.
enum FertiliserType {
  mineral('kg/ha'),
  mineralLiquid('l/ha'),
  naturalSolid('t/ha'),
  naturalLiquid('m³/ha');

  const FertiliserType(this.unit);
  final String unit;

  bool get natural => this == naturalSolid || this == naturalLiquid;

  /// Kilograms of a nutrient per hectare. [content] is % for [mineral], kg in
  /// 100 l for [mineralLiquid] and kg per t or m³ for natural fertilisers.
  double perHa(double dose, double content) =>
      natural ? dose * content : dose * content / 100;
}

/// What a fertiliser brings besides nitrogen.
enum Nutrient {
  p2o5('P2O5'),
  k2o('K2O'),
  cao('CaO'),
  mgo('MgO'),
  so3('SO3');

  const Nutrient(this.formula);
  final String formula;
}

/// Parses "3,5" or "3.5"; null unless the number is above zero.
double? positive(String text) {
  final v = double.tryParse(text.trim().replaceAll(',', '.'));
  return v != null && v > 0 && v.isFinite ? v : null;
}

/// At most one decimal place, with a comma.
String formatAmount(double v) {
  final s = v.toStringAsFixed(1);
  return (s.endsWith('.0') ? s.substring(0, s.length - 2) : s).replaceAll(
    '.',
    ',',
  );
}

String _day(DateTime d) => d.toIso8601String().substring(0, 10);

/// Fertilisation of one crop.
class Fertilisation {
  const Fertilisation({
    required this.id,
    required this.cropId,
    required this.date,
    required this.area,
    required this.cropArea,
    required this.cropName,
    required this.parcels,
    required this.name,
    required this.type,
    required this.dose,
    required this.content,
    this.plotLabel = '',
    this.ploughedOn,
    this.nutrients = const {},
  });

  factory Fertilisation.fromJson(String id, Map<String, Object?> j) =>
      Fertilisation(
        id: id,
        cropId: j['crop_id'] as String,
        date: DateTime.parse(j['date'] as String),
        area: j['area'] as int,
        cropArea: j['crop_area'] as int,
        cropName: j['crop_name'] as String,
        parcels: j['parcels'] as String,
        plotLabel: j['plot_label'] as String? ?? '',
        name: j['name'] as String,
        type: FertiliserType.values.byName(j['type'] as String),
        dose: j['dose'] as String,
        content: j['n_content'] as String,
        nutrients: {
          for (final n in Nutrient.values)
            if ((j['nutrients'] as Map?)?[n.name] case final String v) n: v,
        },
        ploughedOn: j['ploughed_on'] == null
            ? null
            : DateTime.parse(j['ploughed_on'] as String),
      );

  final String id;
  final String cropId;
  final DateTime date;

  /// The fertilised area and, copied at the time of saving, that of the crop.
  final Ares area, cropArea;
  final String cropName, parcels, plotLabel;
  final String name;
  final FertiliserType type;

  /// As typed, in [FertiliserType.unit].
  final String dose, content;

  /// Contents of the other nutrients as typed, on the same basis as [content].
  final Map<Nutrient, String> nutrients;

  /// For natural fertilisers on steep slopes.
  final DateTime? ploughedOn;

  double get nitrogenPerHa =>
      type.perHa(positive(dose) ?? 0, positive(content) ?? 0);
  double nutrientPerHa(Nutrient n) =>
      type.perHa(positive(dose) ?? 0, positive(nutrients[n] ?? '') ?? 0);
  double get nitrogenTotal => nitrogenPerHa * area / 100;

  Map<String, Object?> toJson() => {
    'crop_id': cropId,
    'date': _day(date),
    'area': area,
    'crop_area': cropArea,
    'crop_name': cropName,
    'parcels': parcels,
    'plot_label': plotLabel,
    'name': name,
    'type': type.name,
    'dose': dose,
    'n_content': content,
    'nutrients': {for (final e in nutrients.entries) e.key.name: e.value},
    'ploughed_on': ploughedOn == null ? null : _day(ploughedOn!),
  };
}

/// Average nitrogen from natural fertilisers in [year] per hectare of [land].
double naturalNitrogenPerHa(Iterable<Fertilisation> all, int year, Ares land) {
  if (land <= 0) return 0;
  final kg = all
      .where((f) => f.type.natural && f.date.year == year)
      .fold(0.0, (sum, f) => sum + f.nitrogenTotal);
  return kg / (land / 100);
}

/// Where [date] falls in relation to the periods of the nitrates programme,
/// which depend on the district, the soil and the weather.
String? nitrogenPeriodWarning(
  DateTime date, {
  bool solid = false,
  bool grass = false,
}) {
  if (date.month == 12 || date.month == 1) return 'winter';
  if (date.month == 2) return 'february';
  // the last day: of manure and of grassland later than of the rest
  final last = solid
      ? DateTime(date.year, grass ? 11 : 10, grass ? 30 : 31)
      : DateTime(date.year, 10, grass ? 31 : 25);
  if (date.isAfter(last)) return 'late';
  // some communes have to stop on 15 October
  if (!solid && !grass && date.month == 10 && date.day > 15) return 'autumn';
  return null;
}

/// The columns of the record in annex 10 of the nitrates programme, followed by
/// the product and its own dose. [type] names a fertiliser type.
String fertilisationsCsv(
  Iterable<Fertilisation> all,
  List<String> header,
  String Function(FertiliserType) type,
) {
  final sorted = [
    for (final f in all)
      if (f.nitrogenPerHa > 0) f,
  ]..sort((a, b) => a.date.compareTo(b.date));
  final lines = [
    header,
    for (final f in sorted)
      [
        _day(f.date),
        f.cropName,
        formatHectares(f.cropArea),
        formatHectares(f.area),
        type(f.type),
        formatAmount(f.nitrogenPerHa),
        formatAmount(f.nitrogenTotal),
        f.name,
        '${f.dose} ${f.type.unit}',
        f.content,
        f.parcels,
        f.plotLabel,
        f.ploughedOn == null ? '' : _day(f.ploughedOn!),
      ],
  ];
  return '\uFEFF${lines.map((l) => '${l.map(csvCell).join(';')}\r\n').join()}';
}

/// Every entry with all nutrients per hectare.
String nutrientsCsv(Iterable<Fertilisation> all, List<String> header) {
  final sorted = [...all]..sort((a, b) => a.date.compareTo(b.date));
  final lines = [
    [...header, 'N', for (final n in Nutrient.values) n.formula],
    for (final f in sorted)
      [
        _day(f.date),
        f.cropName,
        f.parcels,
        formatHectares(f.area),
        f.name,
        '${f.dose} ${f.type.unit}',
        formatAmount(f.nitrogenPerHa),
        for (final n in Nutrient.values) formatAmount(f.nutrientPerHa(n)),
      ],
  ];
  return '\uFEFF${lines.map((l) => '${l.map(csvCell).join(';')}\r\n').join()}';
}

enum WorkKind {
  ploughing,
  cultivation,
  sowing,
  harrowing,
  rolling,
  weeding,
  mowing,
  irrigation,
  harvest,
  other,
}

/// A field operation on a crop, planned or done.
class Work {
  const Work({
    required this.id,
    required this.cropId,
    required this.kind,
    required this.date,
    required this.done,
    this.note = '',
    this.depth = '',
    this.machine = '',
    this.worker = '',
    this.hours = '',
    this.plants = '',
    this.tgw = '',
    this.germination = '',
    this.rate = '',
  });

  factory Work.fromJson(String id, Map<String, Object?> j) => Work(
    id: id,
    cropId: j['crop_id'] as String,
    // a kind added by a newer version is shown as other
    kind: WorkKind.values.asNameMap()[j['kind']] ?? WorkKind.other,
    date: DateTime.parse(j['date'] as String),
    done: j['done'] as bool,
    note: j['note'] as String? ?? '',
    depth: j['depth_cm'] as String? ?? '',
    machine: j['machine'] as String? ?? '',
    worker: j['worker'] as String? ?? '',
    hours: j['hours'] as String? ?? '',
    plants: j['plants_m2'] as String? ?? '',
    tgw: j['tgw_g'] as String? ?? '',
    germination: j['germination'] as String? ?? '',
    rate: j['rate_kg_ha'] as String? ?? '',
  );

  final String id;
  final String cropId;
  final WorkKind kind;
  final DateTime date;
  final bool done;
  final String note;

  /// Working depth in cm, the machines used, who did it and for how long.
  final String depth, machine, worker, hours;

  /// Sowing: plants per m², thousand grain weight, germination % and the
  /// seed rate in kg/ha.
  final String plants, tgw, germination, rate;

  Map<String, Object?> toJson() => {
    'crop_id': cropId,
    'kind': kind.name,
    'date': _day(date),
    'done': done,
    'note': note,
    'depth_cm': depth,
    'machine': machine,
    'worker': worker,
    'hours': hours,
    'plants_m2': plants,
    'tgw_g': tgw,
    'germination': germination,
    'rate_kg_ha': rate,
  };
}
