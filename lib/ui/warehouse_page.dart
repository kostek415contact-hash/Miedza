import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/accounts.dart';
import '../domain/business.dart';
import '../l10n/strings.dart';
import 'documents_page.dart';
import 'farm_icons.dart';
import 'widgets.dart';
import 'kit.dart';
import 'stage.dart';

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
      Widget tile(Stock s, double width) {
        final color = s.quantity < 0 ? colors.error : colors.onSurface;
        return SizedBox(
          width: width,
          child: Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _count(context, s),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 10,
                ),
                child: Column(
                  children: [
                    icon(s.key.category, color),
                    Text(
                      '${formatQuantity(s.quantity)} '
                      '${t('unit.${s.key.unit}')}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                    Text(
                      s.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                    if (s.quantity < 0)
                      Text(
                        t('stock.short'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.error, fontSize: 12),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      }

      final worth = items.fold(0.0, (sum, s) => sum + s.value);
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('stock.title')),
          actions: const [TourButton('stock')],
        ),
        bottomNavigationBar: TourMark(
          'stock.add',
          child: FormFooter(
            label: farm.can('document') ? t('stock.bought') : null,
            icon: Icons.add_a_photo_outlined,
            onPressed: () => openPaper(context, farm),
          ),
        ),
        body: PageBody(
          children: [
            TourMark('stock.list', child: Text(t('stock.help'))),
            gap,
            if (items.isEmpty)
              Text(t('stock.empty'), textAlign: TextAlign.center)
            else
              Text(
                t('stock.worth', {'value': formatMoney(worth)}),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            for (final category in {for (final s in items) s.key.category}) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 6),
                child: Text(
                  t('paper.category.${category.name}'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              LayoutBuilder(
                builder: (context, box) {
                  final columns = (box.maxWidth / 130).floor().clamp(2, 5);
                  final width =
                      (box.maxWidth - 8 * (columns - 1)) / columns - 0.1;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in items)
                        if (s.key.category == category) tile(s, width),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      );
    },
  );
}
