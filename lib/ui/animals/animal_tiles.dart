import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../domain/animals/herd.dart';
import '../../l10n/strings.dart';
import 'animal_card.dart';
import '../common/farm_icons.dart';
import 'herd_plan.dart';

typedef Group = ({String key, IconData icon, List<Animal> animals});

/// The animals which need attention, by the reason.
List<Group> animalGroups(Farm farm) {
  final now = farm.today;
  final today = DateTime(now.year, now.month, now.day);
  final present = [
    for (final a in farm.animals)
      if (a.goneEvent.isEmpty) a,
  ];
  bool within(Animal a, Set<String> what, int days) => breedingPlan(
    a,
    today,
    farm.herdDays(a.kind.species),
  ).any((e) => what.contains(e.what) && !e.date.isAfter(addDays(today, days)));
  final treated = {
    for (final x in farm.treatings)
      if ([
        x.meatUntil,
        x.milkUntil,
      ].any((d) => d != null && !d.isBefore(today)))
        x.animal,
  };
  return [
    (
      key: 'withdrawal',
      icon: Icons.medication_outlined,
      animals: [
        for (final a in present)
          if (treated.contains(a.id)) a,
      ],
    ),
    (
      key: 'heat',
      icon: Icons.favorite_border,
      animals: [
        for (final a in present)
          if (within(a, {'heat', 'return'}, 7)) a,
      ],
    ),
    (
      key: 'birth',
      icon: Icons.child_friendly_outlined,
      animals: [
        for (final a in present)
          if (within(a, {'calving', 'farrow'}, 14)) a,
      ],
    ),
    (
      key: 'tag',
      icon: Icons.sell_outlined,
      animals: [
        for (final a in present)
          if (a.tagState != TagState.present) a,
      ],
    ),
  ];
}

/// Tiles with counts; a tap lists the animals.
class AnimalTiles extends StatelessWidget {
  const AnimalTiles({super.key, required this.farm});

  final Farm farm;

  void _list(BuildContext context, Group group) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => ListView(
      shrinkWrap: true,
      children: [
        for (final a in group.animals)
          ListTile(
            leading: FarmIcon(kindIcon(a.kind), size: 32),
            title: Text(a.name.isEmpty ? a.tag : '${a.name} · ${a.tag}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.pop(sheet);
              Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => AnimalCardPage(farm: farm, id: a.id),
                ),
              );
            },
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget tile(Group group) => Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        color: group.animals.isEmpty ? null : colors.tertiaryContainer,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: group.animals.isEmpty ? null : () => _list(context, group),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(group.icon, color: colors.primary),
                    const Spacer(),
                    Text(
                      '${group.animals.length}',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ],
                ),
                Text(t('tiles.${group.key}')),
              ],
            ),
          ),
        ),
      ),
    );
    final groups = animalGroups(farm);
    return Column(
      spacing: 8,
      children: [
        // two tiles in a row, of the same height
        for (var i = 0; i < groups.length; i += 2)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [tile(groups[i]), tile(groups[i + 1])],
            ),
          ),
      ],
    );
  }
}
