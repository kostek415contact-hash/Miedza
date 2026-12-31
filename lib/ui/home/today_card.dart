import '../../data/core/farm.dart';
import '../../l10n/strings.dart';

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
