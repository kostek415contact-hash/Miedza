import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../domain/animals/animals.dart';
import '../../l10n/strings.dart';
import '../animals/animal_pages.dart';
import '../common/stage.dart';
import '../common/widgets.dart';

/// Events the farmer still has to report, the closest deadline first.
List<AnimalEvent> waitingReports(Farm farm) => [
  for (final e in farm.animalEvents)
    if (e.reported == null && e.reportBy != null) e,
]..sort((a, b) => a.reportBy!.compareTo(b.reportBy!));

/// "5 days left", "today" or "overdue".
String daysLeft(DateTime by, DateTime today) {
  final left = DateTime.utc(
    by.year,
    by.month,
    by.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  return left < 0
      ? t('report.late', {'days': -left})
      : left == 0
      ? t('report.today')
      : t('report.left', {'days': left});
}

/// What has to be typed into the agency's system, one line for each thing.
String reportData(AnimalEvent e) => [
  t('animal.kind.${e.kind.name}'),
  '${t('animal.date')}: ${formatDate(e.date)}',
  if (e.tag.isNotEmpty) '${t('animal.tag')}: ${e.tag}',
  if (e.species != Species.cattle)
    '${t('animal.${e.species.name}')}: ${t('animal.heads', {'count': e.count})}',
  if (e.female case final female?) t(female ? 'animal.female' : 'animal.male'),
  if (e.mother.isNotEmpty) '${t('animal.mother')}: ${e.mother}',
  if (e.note.isNotEmpty) e.note,
].join('\n');

/// What to report and what has been reported. The app sends nothing itself.
class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key, required this.farm});

  final Farm farm;

  Future<void> _mark(BuildContext context, AnimalEvent e) async {
    final yes = await confirm(
      context,
      t('animal.mark'),
      t('animal.mark_question'),
      t('animal.mark'),
    );
    if (yes) farm.saveAnimalEvent(e.markReported(farm.today));
  }

  Future<void> _show(BuildContext context, List<AnimalEvent> waiting) {
    final text = waiting.map(reportData).join('\n\n');
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('report.data')),
        content: SingleChildScrollView(child: SelectableText(text)),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: text)),
            child: Text(t('report.copy')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final waiting = waitingReports(farm);
      final done = [
        for (final e in inOrder(farm.animalEvents).reversed)
          if (e.reported != null) e,
      ].take(8).toList();
      final colors = Theme.of(context).colorScheme;
      void open(AnimalEvent e) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => AnimalForm(farm: farm, event: e),
        ),
      );
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('report.title')),
        ),
        bottomNavigationBar: const FormFooter(),
        body: PageBody(
          children: [
            Text(
              t('report.todo', {'count': waiting.length}),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            gap,
            for (final e in waiting)
              Card(
                child: ListTile(
                  title: Text(
                    [
                      animalTitle(e),
                      if (farm.ownerName(e.owner) case final o
                          when o.isNotEmpty)
                        o,
                    ].join(' · '),
                  ),
                  subtitle: Text(
                    '${daysLeft(e.reportBy!, farm.today)} · '
                    '${t('animal.by', {'date': formatDate(e.reportBy!)})}',
                    style: e.reportBy!.isBefore(farm.today)
                        ? TextStyle(color: colors.error)
                        : null,
                  ),
                  trailing: IconButton(
                    tooltip: t('animal.mark'),
                    icon: const Icon(Icons.check),
                    onPressed: () => _mark(context, e),
                  ),
                  onTap: () => open(e),
                ),
              ),
            for (final e in done)
              Card(
                child: ListTile(
                  title: Text(animalTitle(e)),
                  subtitle: Text(
                    t('animal.reported', {'date': formatDate(e.reported!)}),
                  ),
                  trailing: Icon(Icons.check_circle, color: colors.primary),
                  onTap: () => open(e),
                ),
              ),
            gap,
            Text(t('report.how')),
            gap,
            if (waiting.isNotEmpty)
              FilledButton(
                onPressed: () => _show(context, waiting),
                child: Text(t('report.show')),
              ),
          ],
        ),
      );
    },
  );
}
