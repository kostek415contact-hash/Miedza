/// Feed: recipes, batches for the mixer, what they cost and hold, and how much
/// ground it takes to grow the fodder of the herd. Every norm is the farmer's
/// own: none is built in.
library;

import 'dart:math';

/// One ingredient of a recipe and its share in percent.
typedef FeedPart = ({String name, double percent});

class FeedRecipe {
  const FeedRecipe({
    required this.id,
    required this.name,
    required this.parts,
    this.group = '',
    this.mixerKg = 0,
    this.dailyKg = 0,
  });

  factory FeedRecipe.fromData(String id, String name, Map<String, Object?> j) =>
      FeedRecipe(
        id: id,
        name: name,
        group: j['group'] as String? ?? '',
        mixerKg: (j['mixer'] as num?)?.toDouble() ?? 0,
        dailyKg: (j['daily'] as num?)?.toDouble() ?? 0,
        parts: [
          for (final p in j['parts'] as List? ?? const [])
            (
              name: '${(p as Map)['name']}',
              percent: (p['percent'] as num).toDouble(),
            ),
        ],
      );

  final String id, name;

  /// Which animals it is for.
  final String group;

  /// What one load of the mixer takes, and what the animals eat in a day.
  final double mixerKg, dailyKg;
  final List<FeedPart> parts;

  Map<String, Object?> toData() => {
    'group': group,
    'mixer': mixerKg,
    'daily': dailyKg,
    'parts': [
      for (final p in parts) {'name': p.name, 'percent': p.percent},
    ],
  };

  double get percent => parts.fold(0, (sum, p) => sum + p.percent);
}

/// The kilograms of every ingredient in [kg] of the mix. Shares which do not
/// make a hundred are taken in proportion.
List<(String, double)> weigh(FeedRecipe r, double kg) => r.percent <= 0
    ? const []
    : [for (final p in r.parts) (p.name, kg * p.percent / r.percent)];

/// [kg] split into loads of a mixer: full ones and the rest.
List<double> loads(double kg, double mixerKg) {
  if (kg <= 0) return const [];
  if (mixerKg <= 0) return [kg];
  final full = (kg / mixerKg + 1e-9).floor();
  final rest = kg - full * mixerKg;
  return [for (var i = 0; i < full; i++) mixerKg, if (rest > 0.05) rest];
}

/// The mean of a value of the ingredients, weighted by their share: price per
/// kilogram, protein, energy. Null while any ingredient lacks it.
double? blend(FeedRecipe r, double? Function(String name) of) {
  if (r.percent <= 0) return null;
  var sum = 0.0;
  for (final p in r.parts) {
    final value = of(p.name);
    if (value == null) return null;
    sum += value * p.percent;
  }
  return sum / r.percent;
}

/// For how many days the stock lasts when the mix is fed every day: the
/// ingredient which runs out first counts.
({int days, String first})? daysLeft(
  FeedRecipe r,
  double? Function(String name) stockKg,
) {
  if (r.dailyKg <= 0) return null;
  ({int days, String first})? out;
  for (final (name, kg) in weigh(r, r.dailyKg)) {
    final stock = stockKg(name);
    if (stock == null || kg <= 0) continue;
    final days = max(0, (stock / kg).floor());
    if (out == null || days < out.days) out = (days: days, first: name);
  }
  return out;
}

/// The fodder grown at home.
enum Fodder { silage, grain, hay }

/// The crop it comes from, for the yield.
const fodderCrops = {
  Fodder.silage: 'crops.maize',
  Fodder.grain: 'crops.spring_barley',
  Fodder.hay: 'crops.grass',
};

/// Tonnes of each fodder for a year, from the heads of every kind of animal and
/// what one of them gets in a day.
Map<Fodder, double> yearlyTonnes(
  Map<String, int> heads,
  Map<String, Map<Fodder, double>> daily,
) => {
  for (final f in Fodder.values)
    f: heads.entries.fold(
      0.0,
      (sum, e) => sum + e.value * (daily[e.key]?[f] ?? 0) * 365 / 1000,
    ),
};
