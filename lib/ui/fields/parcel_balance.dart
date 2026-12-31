import 'package:material_ui/material_ui.dart';

import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';

/// How much of a parcel its crops take and how much is left, or that they ask
/// for more than there is.
class ParcelBalance extends StatelessWidget {
  const ParcelBalance({super.key, required this.parcel, required this.crops});

  final Parcel parcel;

  /// The crops of one season.
  final Iterable<Crop> crops;

  @override
  Widget build(BuildContext context) {
    final used = peakUsage(parcel.id, crops);
    final over = parcel.overKey(used);
    return Text(
      over != null
          ? t(over, {
              'used': formatHectares(used),
              'area': formatHectares(
                over == 'parcel.over' ? parcel.area : parcel.usable,
              ),
            })
          : t(
              parcel.usable < parcel.area
                  ? 'area.balance_arable'
                  : 'area.balance',
              {
                'arable': formatHectares(parcel.usable),
                'area': formatHectares(parcel.area),
                'used': formatHectares(used),
                // a crop may reach past what the agency counts as arable
                'free': formatArea(
                  parcel.usable > used ? (parcel.usable - used) * 100 : 0,
                ),
              },
            ),
      style: over != null
          ? TextStyle(color: Theme.of(context).colorScheme.error)
          : null,
    );
  }
}
