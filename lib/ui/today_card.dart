import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../l10n/strings.dart';
import 'deadline_pages.dart';
import 'widgets.dart';
import 'work_pages.dart';

typedef Task = ({String text, DateTime date, bool work, String cropId});

/// What waits for today and the next days: deadlines, reports not sent yet and
/// works planned for fields and not marked as done.
List<Task> todayTasks(Farm farm) {
  final now = farm.today;
  final today = DateTime(now.year, now.month, now.day);
  final limit = DateTime(today.year, today.month, today.day + 7);
  return [
    for (final d in farm.dueDates)
      if (!d.date.isAfter(limit) &&
          (d.key == 'due.report' || !d.date.isBefore(today)))
        (text: t(d.key, d.args), date: d.date, work: false, cropId: ''),
    for (final c in farm.crops)
      if (c.season == farm.season && !c.ended)
        for (final w in farm.worksOf(c.id))
          if (!w.done && !w.date.isAfter(limit))
            (
              text: '${t('work.kind.${w.kind.name}')}: ${c.name}',
              date: w.date,
              work: true,
              cropId: c.id,
            ),
  ]..sort((a, b) => a.date.compareTo(b.date));
}

/// "Plan na dziś" on top of the first screen.
class TodayCard extends StatelessWidget {
  const TodayCard({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = farm.today;
    final today = DateTime(now.year, now.month, now.day);
    final tasks = todayTasks(farm);
    void open(Widget page) =>
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: tasks.isEmpty ? null : theme.colorScheme.tertiaryContainer,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(
              t('today.title'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: tasks.isEmpty ? Text(t('today.nothing')) : null,
            trailing: const Icon(Icons.event),
            onTap: () => open(DeadlinesPage(farm: farm)),
          ),
          for (final task in tasks.take(5))
            ListTile(
              dense: true,
              leading: Icon(
                task.date.isBefore(today)
                    ? Icons.warning_amber
                    : task.work
                    ? Icons.agriculture
                    : Icons.notifications_active_outlined,
                color: task.date.isBefore(today)
                    ? theme.colorScheme.error
                    : null,
              ),
              title: Text(task.text),
              subtitle: Text(formatDate(task.date)),
              onTap: () => open(
                task.work
                    ? WorkPage(farm: farm, cropId: task.cropId)
                    : DeadlinesPage(farm: farm),
              ),
            ),
          if (tasks.length > 5)
            TextButton(
              onPressed: () => open(DeadlinesPage(farm: farm)),
              child: Text(t('today.more', {'count': tasks.length - 5})),
            ),
        ],
      ),
    );
  }
}
