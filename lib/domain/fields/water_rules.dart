import '../records/field_work.dart';
import 'models.dart';

/// Rules of the action programme that apply to fertilising [parcel], as text
/// keys with their values.
List<(String, Map<String, Object>)> waterRules(
  Parcel parcel,
  FertiliserType type,
  double nitrogenPerHa,
) {
  final out = <(String, Map<String, Object>)>[];
  final extra = parcel.slope ? 5 : 0;
  final number = parcel.number;
  switch (parcel.water) {
    case NearWater.none:
      break;
    case NearWater.near:
      out.add((
        type == FertiliserType.naturalLiquid
            ? 'water.near_liquid'
            : 'water.near',
        {'number': number, 'm': 5 + extra, 'slurry': 10 + extra},
      ));
    case NearWater.large:
      out.add(('water.large', {'number': number, 'm': 20 + extra}));
  }
  if (parcel.slope) {
    if (!type.natural && nitrogenPerHa > 100) {
      out.add(('water.slope_dose', {'number': number}));
    }
    if (type.natural) out.add(('water.slope_manure', {'number': number}));
  }
  return out;
}
