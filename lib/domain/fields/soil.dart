/// Assessment of a soil test with the limits of the Polish agricultural
/// chemistry stations (mineral soils; P, K by Egner-Riehm, Mg by
/// Schachtschabel, pH in KCl).
library;

/// Agronomic category by the share of fine particles.
enum SoilCategory { veryLight, light, medium, heavy }

/// Five classes of how rich the soil is.
enum SoilClass { veryLow, low, medium, high, veryHigh }

enum LimeNeed { necessary, needed, advisable, limited, unneeded }

/// Upper limits of the four lowest classes, mg per 100 g of soil.
const _p2o5 = [5.0, 10.0, 15.0, 20.0];
const _k2o = {
  SoilCategory.veryLight: [2.5, 7.5, 12.5, 17.5],
  SoilCategory.light: [5.0, 10.0, 15.0, 20.0],
  SoilCategory.medium: [7.5, 12.5, 20.0, 25.0],
  SoilCategory.heavy: [10.0, 15.0, 25.0, 30.0],
};
const _mg = {
  SoilCategory.veryLight: [1.0, 2.0, 4.0, 6.0],
  SoilCategory.light: [2.0, 3.0, 5.0, 7.0],
  SoilCategory.medium: [3.0, 5.0, 7.0, 9.0],
  SoilCategory.heavy: [4.0, 6.0, 10.0, 14.0],
};

SoilClass _classOf(double value, List<double> limits) {
  var i = 0;
  while (i < limits.length && value > limits[i]) {
    i++;
  }
  return SoilClass.values[i];
}

SoilClass phosphorusClass(double p2o5) => _classOf(p2o5, _p2o5);
SoilClass potassiumClass(double k2o, SoilCategory c) => _classOf(k2o, _k2o[c]!);
SoilClass magnesiumClass(double mg, SoilCategory c) => _classOf(mg, _mg[c]!);

/// Highest pH of the classes "necessary" to "limited".
const _ph = {
  SoilCategory.veryLight: [4.0, 4.5, 5.0, 5.5],
  SoilCategory.light: [4.5, 5.0, 5.5, 6.0],
  SoilCategory.medium: [5.0, 5.5, 6.0, 6.5],
  SoilCategory.heavy: [5.5, 6.0, 6.5, 7.0],
};

/// Lime in t CaO/ha for the classes of need; 0 when none.
const _lime = {
  SoilCategory.veryLight: [3.0, 2.0, 1.0, 1.0, 0.0],
  SoilCategory.light: [3.5, 2.5, 1.5, 1.5, 0.0],
  SoilCategory.medium: [4.5, 3.0, 1.7, 1.7, 1.0],
  SoilCategory.heavy: [6.0, 3.0, 2.0, 2.0, 1.0],
};

LimeNeed limeNeed(double ph, SoilCategory c) {
  var i = 0;
  while (i < 4 && ph > _ph[c]![i]) {
    i++;
  }
  return LimeNeed.values[i];
}

double limeDose(double ph, SoilCategory c) => _lime[c]![limeNeed(ph, c).index];

/// A laboratory result for one parcel. Values may be left out.
class SoilTest {
  const SoilTest({
    required this.id,
    required this.parcelId,
    required this.date,
    required this.category,
    this.ph = '',
    this.p2o5 = '',
    this.k2o = '',
    this.mg = '',
  });

  factory SoilTest.fromJson(String id, Map<String, Object?> j) => SoilTest(
    id: id,
    parcelId: j['parcel_id'] as String,
    date: DateTime.parse(j['date'] as String),
    category: SoilCategory.values.byName(j['category'] as String),
    ph: j['ph'] as String? ?? '',
    p2o5: j['p2o5'] as String? ?? '',
    k2o: j['k2o'] as String? ?? '',
    mg: j['mg'] as String? ?? '',
  );

  final String id;
  final String parcelId;
  final DateTime date;
  final SoilCategory category;
  final String ph, p2o5, k2o, mg;

  /// Tests are meant to be repeated every 3 to 5 years.
  bool old(DateTime today) =>
      date.isBefore(DateTime(today.year - 4, today.month, today.day));

  Map<String, Object?> toJson() => {
    'parcel_id': parcelId,
    'date': date.toIso8601String().substring(0, 10),
    'category': category.name,
    'ph': ph,
    'p2o5': p2o5,
    'k2o': k2o,
    'mg': mg,
  };
}
