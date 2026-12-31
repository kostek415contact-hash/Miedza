import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/core/store.dart';
import '../../domain/system/accounts.dart';
import '../../domain/office/business.dart';
import '../../l10n/strings.dart';
import 'documents_page.dart';
import '../common/farm_icons.dart';
import '../common/widgets.dart';
import '../common/kit.dart';
import '../common/stage.dart';
import '../common/mock.dart';
import '../records/barcode_page.dart';
import 'profit_page.dart';
import 'market_page.dart';
import '../office/duties_page.dart';
import '../animals/feed_page.dart';

class WarehousePage extends StatelessWidget {
  const WarehousePage({super.key, required this.farm});

  final Farm farm;

  /// A count of one item is a document with one line.
  Future<void> _count(BuildContext context, Stock item) async {
    var typed = formatQuantity(item.quantity < 0 ? 0 : item.quantity);
    final result = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('stock.count_title', {'name': item.name})),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t('stock.moves', {
                'bought': formatQuantity(item.bought),
                'used': formatQuantity(item.used),
                'unit': t('unit.${item.key.unit}'),
              }),
            ),
            TextFormField(
              initialValue: typed,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (v) => typed = v,
              decoration: InputDecoration(
                suffixText: t('unit.${item.key.unit}'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('action.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, amount(typed)),
            child: Text(t('action.save')),
          ),
        ],
      ),
    );
    if (result == null) return;
    farm.savePaper(
      Paper(
        id: Store.newId(),
        kind: PaperKind.count,
        date: farm.today,
        lines: [
          Line(
            name: item.name,
            category: item.key.category,
            quantity: result,
            unit: item.key.unit,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final items = warehouse(farm.papers, farm.used);
      final colors = Theme.of(context).colorScheme;
      Widget icon(Category c, Color color) => switch (c) {
        Category.spray => FarmIcon('spray', color: color),
        Category.fertiliser => FarmIcon('spread', color: color),
        Category.seed => FarmIcon('seed', color: color),
        Category.feed => FarmIcon('harvest', color: color),
        Category.medicine => Icon(Icons.medication_outlined, color: color),
        Category.fuel => Icon(Icons.local_gas_station, color: color),
        _ => FarmIcon('store', color: color),
      };
      final worth = items.fold(0.0, (sum, s) => sum + s.value);
      final kinds = {for (final s in items) s.key.category}.toList();
      var chosen = -1;
      void go(Widget page) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              ListenableBuilder(listenable: farm, builder: (_, _) => page),
        ),
      );
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('stock.title')),
          actions: [TourButton('stock', farm: farm)],
        ),
        bottomNavigationBar: Navigator.canPop(context)
            ? const FormFooter()
            : null,
        body: PageBody(
          children: [
            if (farm.can('document'))
              TourMark(
                'stock.add',
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(64),
                  ),
                  onPressed: () => openPaper(context, farm),
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: Text(t('stock.bought')),
                ),
              ),
            gap,
            Pairs(
              children: [
                RowButton(
                  icon: const Icon(Icons.qr_code_scanner),
                  label: t('stock.scan'),
                  onTap: () => go(BarcodePage(farm: farm)),
                ),
                TourMark(
                  'stock.papers',
                  child: RowButton(
                    icon: const Icon(Icons.receipt_long),
                    label: t('paper.title'),
                    onTap: () => go(DocumentsPage(farm: farm)),
                  ),
                ),
                TourMark(
                  'stock.money',
                  child: RowButton(
                    icon: const Icon(Icons.savings_outlined),
                    label: t('profit.title'),
                    onTap: () => go(ProfitPage(farm: farm)),
                  ),
                ),
                RowButton(
                  icon: const Icon(Icons.sell_outlined),
                  label: t('stock.sales'),
                  onTap: () => go(SalesPage(farm: farm)),
                ),
              ],
            ),
            gap,
            StatefulBuilder(
              builder: (context, set) => TourMark(
                'stock.list',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (kinds.length > 1) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (var i = -1; i < kinds.length; i++)
                            ChoiceChip(
                              label: Text(
                                i < 0
                                    ? t('stock.all')
                                    : t('paper.category.${kinds[i].name}'),
                              ),
                              showCheckmark: false,
                              selected: chosen == i,
                              onSelected: (_) => set(() => chosen = i),
                            ),
                        ],
                      ),
                      gap,
                    ],
                    if (items.isEmpty)
                      Text(t('stock.empty'), textAlign: TextAlign.center),
                    for (final s in items)
                      if (chosen < 0 || s.key.category == kinds[chosen])
                        InfoCard(
                          leading: icon(
                            s.key.category,
                            s.quantity < 0 ? colors.error : colors.onSurface,
                          ),
                          title: s.name,
                          sub: [
                            t('paper.category.${s.key.category.name}'),
                            if (s.quantity < 0) t('stock.short'),
                          ].join(' · '),
                          trailing:
                              '${formatQuantity(s.quantity)} '
                              '${t('unit.${s.key.unit}')}',
                          onTap: () => _count(context, s),
                        ),
                  ],
                ),
              ),
            ),
            if (items.isNotEmpty)
              Text(t('stock.worth', {'value': formatMoney(worth)})),
            Explain(children: [Text(t('stock.help'))]),
            Fold(
              title: t('more.tools'),
              children: [
                for (final (label, page) in <(String, Widget)>[
                  ('shop.title', ShoppingPage(farm: farm)),
                  ('duty.money', MoneyDutiesPage(farm: farm)),
                  ('feedmix.title', FeedMixPage(farm: farm)),
                ])
                  InfoCard(title: t(label), onTap: () => go(page)),
              ],
            ),
          ],
        ),
      );
    },
  );
}
