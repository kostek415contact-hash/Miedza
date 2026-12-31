part of 'start_page.dart';

/// Up to three urgent things in one card.
class _Today extends StatelessWidget {
  const _Today({required this.farm, this.cards = false});

  final Farm farm;

  /// One card for each thing, as on the computer.
  final bool cards;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final now = farm.today;
    final today = DateTime(now.year, now.month, now.day);
    final tasks = todayTasks(farm);
    void open(Widget page) => Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            ListenableBuilder(listenable: farm, builder: (_, _) => page),
      ),
    );
    final late = colors.tertiary;
    if (!cards) {
      final first = farm.parcels.isEmpty && farm.can('parcel');
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tasks.isEmpty
                    ? t('start.nothing')
                    : t('start.today', {'count': tasks.length}),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (first)
                InkWell(
                  onTap: () => open(ParcelForm(farm: farm)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      t('start.first'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              for (final task in tasks.take(3))
                InkWell(
                  onTap: () => open(
                    task.work
                        ? WorkPage(farm: farm, cropId: task.cropId)
                        : DeadlinesPage(farm: farm),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Text(
                      '${task.text} · ${formatDate(task.date)}',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: task.date.isBefore(today) ? late : null,
                      ),
                    ),
                  ),
                ),
              LinkRow(
                label: t('start.more'),
                onTap: () => open(DeadlinesPage(farm: farm)),
              ),
            ],
          ),
        ),
      );
    }
    final heading = Text(
      tasks.isEmpty
          ? t('start.nothing')
          : t('start.today', {'count': tasks.length}),
      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
    );
    Widget row(
      Widget icon,
      String text,
      String? under,
      VoidCallback onTap, {
      bool urgent = false,
    }) => Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      shape: urgent
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: colors.tertiary, width: 3),
            )
          : null,
      child: ListTile(
        leading: icon,
        title: Text(
          text,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: urgent ? colors.tertiary : null,
          ),
        ),
        subtitle: under == null ? null : Text(under),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        const SizedBox(height: 8),
        if (farm.parcels.isEmpty && farm.can('parcel'))
          row(
            const FarmIcon('map', size: 28),
            t('start.first'),
            null,
            () => open(ParcelForm(farm: farm)),
          ),
        for (final task in tasks.take(3))
          row(
            Icon(
              task.date.isBefore(today)
                  ? Icons.warning_amber
                  : task.work
                  ? Icons.agriculture
                  : Icons.notifications_active_outlined,
              color: task.date.isBefore(today) ? colors.tertiary : null,
            ),
            task.text,
            formatDate(task.date),
            () => open(
              task.work
                  ? WorkPage(farm: farm, cropId: task.cropId)
                  : DeadlinesPage(farm: farm),
            ),
            // due within three days counts as urgent
            urgent: task.date.difference(today).inDays <= 3,
          ),
        row(
          const Icon(Icons.event),
          t('start.more'),
          null,
          () => open(DeadlinesPage(farm: farm)),
        ),
      ],
    );
  }
}
