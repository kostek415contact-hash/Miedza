import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../domain/system/accounts.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';
import 'documents_page.dart';
import '../records/records_page.dart';
import '../common/stage.dart';
import '../common/widgets.dart';
import '../common/mock.dart';
import '../office/duties_page.dart';
import '../fields/fields_page.dart';
import '../guide/tour.dart';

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
      void details(String title, List<Widget> children) =>
          showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            builder: (context) => SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: card(title, children),
              ),
            ),
          );
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('profit.title')),
        ),
        body: PageBody(
          maxWidth: 1100,
          children: split(
            context,
            [
              TourMark('profit.season', child: SeasonPicker(farm: farm)),
              gap,
              TourMark(
                'profit.left',
                child: InfoCard(
                  title: t('profit.left', {
                    'money': formatMoney(year.income - year.spending),
                  }),
                  warn: year.income < year.spending,
                  sub:
                      '${t('profit.income')}: ${formatMoney(year.income)} · '
                      '${t('profit.spending')}: ${formatMoney(year.spending)}',
                ),
              ),
              if (year.byCategory.isNotEmpty)
                Fold(
                  title: t('profit.by_category'),
                  children: [
                    for (final e in year.byCategory.entries)
                      row(t('paper.category.${e.key.name}'), e.value),
                  ],
                ),
            ],
            [
              Head(t('profit.fields')),
              if (crops.isEmpty)
                Text(t('profit.no_crops'), textAlign: TextAlign.center),
              for (final c in crops)
                if (results[c.id] case final r?)
                  if ([c.plotLabel, c.name].where((s) => s.isNotEmpty).join(' ')
                      case final name)
                    InfoCard(
                      title: name,
                      warn: r.result < 0,
                      sub: [
                        '${formatHectares(c.area)} ha',
                        if (c.area > 0)
                          '${t('profit.per_ha')}: ${formatMoney(r.result * 100 / c.area)}',
                        if (r.unpriced.isNotEmpty)
                          t('profit.unpriced', {
                            'names': (r.unpriced.toList()..sort()).join(', '),
                          }),
                      ].join(' · '),
                      trailing: formatMoney(r.result),
                      onTap: () =>
                          details('$name · ${formatHectares(c.area)} ha', [
                            row(t('profit.income'), r.income),
                            row(t('profit.material'), r.material),
                            row(t('profit.direct'), r.direct),
                            const Divider(),
                            row(t('profit.result'), r.result, strong: true),
                            if (c.area > 0)
                              row(t('profit.per_ha'), r.result * 100 / c.area),
                          ]),
                    ),
              Fold(
                title: t('profit.how'),
                children: [Text(t('profit.crops_help'))],
              ),
              LinkRow(
                label: t('duty.money'),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => MoneyDutiesPage(farm: farm),
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: FormFooter(
          label: crops.isEmpty ? null : t('profit.export.short'),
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
