import 'field_work.dart';
import '../fields/models.dart';
import '../office/schemes.dart';

/// What is being entered: a field work, a spray or a fertilisation.
typedef Operation = ({WorkKind? work, bool spray, bool fertiliser});

const Operation sprayOperation = (work: null, spray: true, fertiliser: false);
const Operation fertiliserOperation = (
  work: null,
  spray: false,
  fertiliser: true,
);
Operation workOperation(WorkKind kind) =>
    (work: kind, spray: false, fertiliser: false);

/// A reminder shown while an entry is being written. A [warning] means the
/// entry seems to go against a condition. [scheme] is null for a norm, whose
/// text is then under [key].
typedef Hint = ({EcoScheme? scheme, String key, bool warning, String parcels});

/// Month and day as one number, to compare parts of a year.
int _md(DateTime d) => d.month * 100 + d.day;

/// Whether the condition of [scheme] is worth a reminder, and whether the
/// operation seems to break it. Null when it has nothing to do with it.
bool? _scheme(EcoScheme scheme, Operation op, DateTime date) {
  final work = op.work;
  final md = _md(date);
  final tillage =
      work == WorkKind.ploughing ||
      work == WorkKind.cultivation ||
      work == WorkKind.harrowing ||
      work == WorkKind.weeding;
  final sowing = work == WorkKind.sowing;
  final harvest = work == WorkKind.harvest;
  final mowing = work == WorkKind.mowing;
  return switch (scheme) {
    EcoScheme.extensiveGrass =>
      work == WorkKind.ploughing ? true : (mowing ? false : null),
    // kept until 15 February; no plant protection in undersown crops
    EcoScheme.catchCrop =>
      (tillage || sowing || op.spray) && (md <= 215 || md >= 701)
          ? false
          : null,
    EcoScheme.nutrientPlan ||
    EcoScheme.nutrientPlanLime => op.fertiliser ? false : null,
    EcoScheme.cropStructure => sowing ? false : null,
    EcoScheme.manure12h ||
    EcoScheme.slurryApplied => op.fertiliser ? false : null,
    EcoScheme.simplifiedTillage =>
      work == WorkKind.ploughing
          ? true
          : (tillage || sowing || harvest || op.spray ? false : null),
    EcoScheme.straw => harvest || op.spray ? false : null,
    // no mowing, grazing, fertiliser or plant protection until 31 August
    EcoScheme.pollinators =>
      (mowing || harvest || op.spray || op.fertiliser) && md <= 831
          ? true
          : (tillage || sowing ? false : null),
    EcoScheme.integratedProduction => op.spray ? false : null,
    EcoScheme.certifiedSeed => sowing ? false : null,
    EcoScheme.biological => op.spray || op.fertiliser ? false : null,
    EcoScheme.waterRetention => work == WorkKind.irrigation ? false : null,
    // nothing is produced from 1 January to 31 July
    EcoScheme.fallow =>
      (sowing || harvest || mowing || op.fertiliser) && md <= 731
          ? true
          : (tillage || op.spray ? false : null),
  };
}

/// Reminders for [op] done on [date] on [parcels].
List<Hint> fieldHints({
  required Operation op,
  required DateTime date,
  required List<Parcel> parcels,
  required List<Declaration> declarations,
}) {
  final md = _md(date);
  final found = <EcoScheme, ({bool warning, Set<String> parcels})>{};
  for (final d in declarations) {
    // a winter catch crop runs into the next year
    final earlier = d.season == date.year - 1 && md <= 215;
    if (d.season != date.year && !earlier) continue;
    final parcel = parcels.where((p) => p.id == d.parcelId).firstOrNull;
    if (parcel == null) continue;
    for (final scheme in d.schemes) {
      if (d.season != date.year && scheme != EcoScheme.catchCrop) continue;
      final warning = _scheme(scheme, op, date);
      if (warning == null) continue;
      final entry = found[scheme] ??= (warning: warning, parcels: {});
      entry.parcels.add(parcel.number);
    }
  }
  final out = <Hint>[
    for (final e in found.entries)
      (
        scheme: e.key,
        key: 'scheme.${e.key.name}',
        warning: e.value.warning,
        parcels: e.value.parcels.join(', '),
      ),
  ];
  Hint norm(String key, Iterable<Parcel> on) => (
    scheme: null,
    key: key,
    warning: false,
    parcels: on.map((p) => p.number).join(', '),
  );
  final ploughing = op.work == WorkKind.ploughing;
  final sloped = parcels.where((p) => p.slope);
  if ((ploughing || op.work == WorkKind.sowing) && sloped.isNotEmpty) {
    out.add(norm('norm.gaec5', sloped));
  }
  // bare soil after harvest, before 15 October
  if (ploughing && md >= 701 && md <= 1015 && parcels.isNotEmpty) {
    out.add(norm('norm.gaec6', parcels));
  }
  // what seems broken comes first
  return [...out.where((h) => h.warning), ...out.where((h) => !h.warning)];
}
