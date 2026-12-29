import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import '../l10n/strings.dart';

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
    final over = used > parcel.area;
    return Text(
      over
          ? t('parcel.over', {
              'used': formatHectares(used),
              'area': formatHectares(parcel.area),
            })
          : t('area.balance', {
              'area': formatHectares(parcel.area),
              'used': formatHectares(used),
              'free': formatArea((parcel.area - used) * 100),
            }),
      style: over
          ? TextStyle(color: Theme.of(context).colorScheme.error)
          : null,
    );
  }
}
