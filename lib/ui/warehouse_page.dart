import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/accounts.dart';
import '../domain/business.dart';
import '../l10n/strings.dart';
import 'documents_page.dart';
import 'widgets.dart';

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
        content: TextFormField(
          initialValue: typed,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (v) => typed = v,
          decoration: InputDecoration(suffixText: t('unit.${item.key.unit}')),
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
      final worth = items.fold(0.0, (sum, s) => sum + s.value);
      Category? last;
      return Scaffold(
        appBar: AppBar(title: Text(t('stock.title'))),
        body: PageBody(
          children: [
            Text(t('stock.help')),
            gap,
            if (farm.can('document'))
              FilledButton.icon(
                onPressed: () => openPaper(context, farm),
                icon: const Icon(Icons.add),
                label: Text(t('paper.add')),
              ),
            gap,
            if (items.isEmpty)
              Text(t('stock.empty'), textAlign: TextAlign.center)
            else
              Text(
                t('stock.worth', {'value': formatMoney(worth)}),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            for (final s in items) ...[
              if (s.key.category != last)
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Text(
                    t('paper.category.${(last = s.key.category).name}'),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              Card(
                child: ListTile(
                  title: Text(s.name),
                  subtitle: Text(
                    s.quantity < 0
                        ? t('stock.negative')
                        : t('stock.moves', {
                            'bought': formatQuantity(s.bought),
                            'used': formatQuantity(s.used),
                            'unit': t('unit.${s.key.unit}'),
                          }),
                    style: s.quantity < 0
                        ? TextStyle(color: colors.error)
                        : null,
                  ),
                  trailing: Text(
                    '${formatQuantity(s.quantity)} ${t('unit.${s.key.unit}')}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: s.quantity < 0 ? colors.error : null,
                    ),
                  ),
                  onTap: () => _count(context, s),
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}
