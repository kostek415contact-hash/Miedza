import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../domain/records/hints.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';
import 'farm_icons.dart';

/// The eco-scheme and norm reminders for an entry about [crops].
class HintBoxes extends StatelessWidget {
  const HintBoxes({
    super.key,
    required this.farm,
    required this.operation,
    required this.crops,
    required this.date,
  });

  final Farm farm;
  final Operation operation;
  final Iterable<Crop> crops;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final ids = {
      for (final c in crops)
        for (final part in c.parts) part.parcelId,
    };
    final hints = fieldHints(
      op: operation,
      date: date,
      parcels: [
        for (final p in farm.parcels)
          if (ids.contains(p.id)) p,
      ],
      declarations: farm.declarations,
    );
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final h in hints)
          Card(
            color: h.warning || h.scheme == null
                ? colors.tertiaryContainer
                : colors.secondaryContainer,
            child: ListTile(
              leading: h.warning
                  ? Icon(Icons.warning_amber, color: colors.tertiary)
                  : h.scheme == null
                  ? Icon(Icons.menu_book_outlined, color: colors.tertiary)
                  : FarmIcon('seed', color: colors.primary),
              title: Text(
                h.scheme == null
                    ? t('${h.key}.title')
                    : t('hint.scheme', {'name': t(h.key)}),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                [
                  if (h.warning) t('hint.conflict'),
                  t(h.scheme == null ? h.key : '${h.key}.rules'),
                  t('parcel.title', {'number': h.parcels}),
                ].join('\n'),
              ),
            ),
          ),
      ],
    );
  }
}
