/// Money and paper a farm has to keep in mind: payments, the refund of the
/// excise on diesel, compulsory insurance and the nitrates programme.
library;

import '../animals/herd.dart';

/// The next working day, when [day] is a weekend or a fixed holiday.
DateTime workingDay(DateTime day) {
  const holidays = {
    (1, 1),
    (1, 6),
    (5, 1),
    (5, 3),
    (8, 15),
    (11, 1),
    (11, 11),
    (12, 24),
    (12, 25),
    (12, 26),
  };
  var d = day;
  while (d.weekday > DateTime.friday || holidays.contains((d.month, d.day))) {
    d = DateTime(d.year, d.month, d.day + 1);
  }
  return d;
}

/// One regular payment. [key] names its text, [number] is the quarter or rate.
typedef Payment = ({String id, String key, int number, DateTime date});

/// KRUS contributions by the quarter and the four rates of the farm tax.
List<Payment> payments(int year, {bool krus = true, bool tax = true}) => [
  if (krus)
    for (final (i, (month, day)) in const [
      (1, 31),
      (4, 30),
      (7, 31),
      (10, 31),
    ].indexed)
      (
        id: 'krus-$year-${i + 1}',
        key: 'krus',
        number: i + 1,
        date: workingDay(DateTime(year, month, day)),
      ),
  if (tax)
    for (final (i, month) in const [3, 5, 9, 11].indexed)
      (
        id: 'tax-$year-${i + 1}',
        key: 'tax',
        number: i + 1,
        date: workingDay(DateTime(year, month, 15)),
      ),
];

/// Złoty given back for a litre in 2027, as in 2026.
const exciseRate = 1.48;

/// Litres a year for a hectare, a livestock unit and a pig.
const litresPerHa = 110, litresPerUnit = 40, litresPerPig = 4;

/// One application to the commune: round 1 in February with the invoices of
/// August to January, round 2 in August with those of February to July.
typedef ExciseRound = ({
  int year,
  int round,
  DateTime from,
  DateTime to,
  DateTime opens,
  DateTime closes,
});

ExciseRound exciseRound(int year, int round) => (
  year: year,
  round: round,
  from: round == 1 ? DateTime(year - 1, 8) : DateTime(year, 2),
  to: round == 1 ? DateTime(year, 1, 31) : DateTime(year, 7, 31),
  opens: DateTime(year, round == 1 ? 2 : 8),
  closes: workingDay(round == 1 ? DateTime(year, 3, 0) : DateTime(year, 8, 31)),
);

/// The round which is open or opens next.
ExciseRound nextExciseRound(DateTime today) => [
  exciseRound(today.year, 1),
  exciseRound(today.year, 2),
  exciseRound(today.year + 1, 1),
].firstWhere((r) => !r.closes.isBefore(today));

/// The yearly limit in litres.
double exciseLimit(double hectares, double units, double pigs) =>
    hectares * litresPerHa + units * litresPerUnit + pigs * litresPerPig;

/// Litres which count: those bought, up to what is left of the limit.
double exciseLitres(double bought, double limit, double used) {
  final left = limit - used;
  return left <= 0 ? 0 : (bought < left ? bought : left);
}

/// A rough livestock unit of one animal, to be checked against the paper of
/// ARiMR which gives the yearly average.
double livestockUnit(HerdKind kind) => switch (kind) {
  HerdKind.bull => 1.4,
  HerdKind.cow => 1,
  HerdKind.heifer => 0.8,
  HerdKind.calf => 0.15,
  HerdKind.ewe => 0.1,
  HerdKind.ram => 0.12,
  HerdKind.lamb => 0.05,
  HerdKind.nanny || HerdKind.buck => 0.15,
  HerdKind.kid => 0.05,
  HerdKind.sow => 0.35,
  HerdKind.gilt || HerdKind.boar => 0.25,
  HerdKind.fatteners => 0.14,
  HerdKind.weaners => 0.02,
};

/// The texts of what the nitrates programme asks of a farm of this size.
List<String> nitrogenDuties(double hectares, double units) => [
  if (hectares >= 10 || units >= 10) ...[
    'duty.n.log',
    'duty.n.plan',
  ] else
    'duty.n.small',
  if (hectares > 100 || units > 60) 'duty.n.contracts',
];
