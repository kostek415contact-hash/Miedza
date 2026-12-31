import '../fields/models.dart';

/// One product of a tank mix. The name and permit number are copied into the
/// record, so later changes of a register never rewrite history.
class UsedProduct {
  const UsedProduct({
    required this.name,
    required this.dose,
    this.permitNo = '',
    this.unit = 'l/ha',
    this.preHarvestDays,
    this.labelMaxDose,
    this.labelDoseUnit = '',
    this.maxPerSeason,
    this.intervalDays,
  });

  factory UsedProduct.fromJson(Map<String, Object?> j) => UsedProduct(
    name: j['name'] as String,
    permitNo: j['permit_no'] as String? ?? '',
    dose: j['dose'] as String,
    unit: j['unit'] as String,
    preHarvestDays: j['pre_harvest_days'] as int?,
    labelMaxDose: (j['label_max_dose'] as num?)?.toDouble(),
    labelDoseUnit: j['label_dose_unit'] as String? ?? '',
    maxPerSeason: j['max_per_season'] as int?,
    intervalDays: j['interval_days'] as int?,
  );

  final String name;
  final String permitNo;
  final String dose;
  final String unit;

  /// Days that must pass before harvest, from the label. Null when not given.
  final int? preHarvestDays;

  /// Limits read from the label for this crop.
  final double? labelMaxDose;
  final String labelDoseUnit;
  final int? maxPerSeason, intervalDays;

  Map<String, Object?> toJson() => {
    'name': name,
    'permit_no': permitNo,
    'dose': dose,
    'unit': unit,
    'pre_harvest_days': preHarvestDays,
    'label_max_dose': labelMaxDose,
    'label_dose_unit': labelDoseUnit,
    'max_per_season': maxPerSeason,
    'interval_days': intervalDays,
  };
}

/// A plant protection treatment of one crop (area use).
class Treatment {
  const Treatment({
    required this.id,
    required this.cropId,
    required this.date,
    required this.area,
    required this.products,
    required this.cropName,
    required this.parcels,
    this.plotLabel = '',
    this.eppo = '',
    this.time = '',
    this.bbch = '',
    this.reason = '',
    this.temperature = '',
    this.wind = '',
    this.weatherSource = '',
  });

  factory Treatment.fromJson(String id, Map<String, Object?> j) => Treatment(
    id: id,
    cropId: j['crop_id'] as String,
    date: DateTime.parse(j['date'] as String),
    area: j['area'] as int,
    products: [
      for (final p in j['products'] as List)
        UsedProduct.fromJson((p as Map).cast<String, Object?>()),
    ],
    cropName: j['crop_name'] as String,
    parcels: j['parcels'] as String,
    plotLabel: j['plot_label'] as String? ?? '',
    eppo: j['eppo'] as String? ?? '',
    time: j['time'] as String? ?? '',
    bbch: j['bbch'] as String? ?? '',
    reason: j['reason'] as String? ?? '',
    temperature: j['temperature'] as String? ?? '',
    wind: j['wind'] as String? ?? '',
    weatherSource: j['weather_source'] as String? ?? '',
  );

  final String id;
  final String cropId;
  final DateTime date;
  final Ares area;
  final List<UsedProduct> products;

  // copied from the crop at the time of saving
  final String cropName;
  final String parcels;
  final String plotLabel;
  final String eppo;

  final String time;
  final String bbch;
  final String reason;

  /// Weather during the treatment: °C, m/s and where the numbers came from.
  final String temperature;
  final String wind;
  final String weatherSource;

  /// First day the crop may be harvested, or null when no product states a
  /// pre-harvest interval.
  DateTime? get harvestFrom {
    int? days;
    for (final p in products) {
      final d = p.preHarvestDays;
      if (d != null && (days == null || d > days)) days = d;
    }
    return days == null
        ? null
        : DateTime(date.year, date.month, date.day + days);
  }

  /// Data an inspection would expect that is still empty, as the ends of
  /// text keys.
  List<String> get missing => [
    if (products.any((p) => p.permitNo.isEmpty)) 'permit',
    if (eppo.isEmpty) 'eppo',
    if (bbch.isEmpty) 'bbch',
    if (time.isEmpty) 'time',
    if (reason.isEmpty) 'reason',
  ];

  bool get incomplete => missing.isNotEmpty;

  Map<String, Object?> toJson() => {
    'crop_id': cropId,
    'date': date.toIso8601String().substring(0, 10),
    'area': area,
    'products': [for (final p in products) p.toJson()],
    'crop_name': cropName,
    'parcels': parcels,
    'plot_label': plotLabel,
    'eppo': eppo,
    'time': time,
    'bbch': bbch,
    'reason': reason,
    'temperature': temperature,
    'wind': wind,
    'weather_source': weatherSource,
  };
}

/// The latest end of a pre-harvest interval among [treatments] of one crop.
DateTime? harvestAllowedFrom(Iterable<Treatment> treatments) {
  DateTime? latest;
  for (final t in treatments) {
    final from = t.harvestFrom;
    if (from != null && (latest == null || from.isAfter(latest))) latest = from;
  }
  return latest;
}
