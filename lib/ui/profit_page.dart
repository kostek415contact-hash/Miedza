import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../domain/accounts.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import 'documents_page.dart';
import 'records_page.dart';
import 'stage.dart';
import 'widgets.dart';

class ProfitPage extends StatelessWidget {
  const ProfitPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final theme = Theme.of(context);
      final papers = farm.papers;
      final year = yearTotals(papers, farm.season);
      final results = cropResults(
        crops: farm.crops,
        papers: papers,
        used: farm.used,
      );
      final crops = [
        for (final c in farm.crops)
          if (c.season == farm.season) c,
      ];
      Widget row(String label, double value, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            Text(
              formatMoney(value),
              style: TextStyle(
                fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
                color: strong && value < 0 ? theme.colorScheme.error : null,
              ),
            ),
          ],
        ),
      );
      Widget card(String title, List<Widget> children) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              ...children,
            ],
          ),
        ),
      );
      final best = [for (final c in crops) (results[c.id]?.result ?? 0).abs()]
          .fold(0.0, (a, b) => a > b ? a : b);
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('profit.title')),
        ),
        body: PageBody(
          children: [
            card(t('profit.year', {'year': farm.season}), [
              Text(
                formatMoney(year.income - year.spending),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: year.income < year.spending
                      ? theme.colorScheme.error
                      : null,
                ),
              ),
              row(t('profit.income'), year.income),
              row(t('profit.spending'), year.spending),
              const Divider(),
              row(
                t('profit.result'),
                year.income - year.spending,
                strong: true,
              ),
              if (year.byCategory.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final e in year.byCategory.entries)
                  row('· ${t('paper.category.${e.key.name}')}', e.value),
              ],
            ]),
            gap,
            Text(t('profit.crops_help')),
            gap,
            if (crops.isEmpty)
              Text(t('profit.no_crops'), textAlign: TextAlign.center),
            for (final c in crops)
              if (results[c.id] case final r?)
                card(
                  '${[c.plotLabel, c.name].where((s) => s.isNotEmpty).join(' ')} · ${formatHectares(c.area)} ha',
                  [
                    LinearProgressIndicator(
                      value: best == 0 ? 0 : r.result.abs() / best,
                      minHeight: 10,
                      borderRadius: BorderRadius.circular(99),
                      color: r.result < 0 ? theme.colorScheme.error : null,
                    ),
                    const SizedBox(height: 6),
                    row(t('profit.income'), r.income),
                    row(t('profit.material'), r.material),
                    row(t('profit.direct'), r.direct),
                    const Divider(),
                    row(t('profit.result'), r.result, strong: true),
                    if (c.area > 0)
                      row(t('profit.per_ha'), r.result * 100 / c.area),
                    if (r.unpriced.isNotEmpty)
                      Text(
                        t('profit.unpriced', {
                          'names': (r.unpriced.toList()..sort()).join(', '),
                        }),
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                  ],
                ),
          ],
        ),
        bottomNavigationBar: FormFooter(
          label: crops.isEmpty ? null : t('profit.export'),
          onPressed: () => saveToFile(
            context,
            'miedza-wynik-upraw-${farm.season}.csv',
            utf8.encode(
              resultsCsv(crops, results, [
                for (var i = 1; i <= 7; i++) t('profit.column$i'),
              ]),
            ),
          ),
          back: Navigator.canPop(context),
        ),
      );
    },
  );
}
