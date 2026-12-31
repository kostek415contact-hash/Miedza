import 'package:material_ui/material_ui.dart';

import '../data/duties.dart';
import '../data/farm.dart';
import '../domain/accounts.dart';
import '../domain/business.dart';
import '../domain/models.dart';
import '../domain/records_pdf.dart';
import '../l10n/strings.dart';
import 'document_form.dart';
import 'links.dart';
import 'records_page.dart';
import 'widgets.dart';
import 'stage.dart';
import 'kit.dart';

String _number(double v) => v == v.roundToDouble()
    ? '${v.round()}'
    : v.toStringAsFixed(2).replaceAll('.', ',');

Widget _head(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(top: 16, bottom: 6),
  child: Text(text, style: Theme.of(context).textTheme.titleLarge),
);

/// The average price of each thing sold, per unit of the warehouse.
Map<(String, String), double> salePrices(Iterable<Paper> papers) {
  final sums = <(String, String), (double, double)>{};
  for (final p in papers.where((p) => p.sale)) {
    for (final l in p.lines) {
      final base = toBase(l.quantity, l.unit);
      if (base == null || base.$1 <= 0 || l.value <= 0) continue;
      final key = (l.name.trim(), base.$2);
      final old = sums[key] ?? (0, 0);
      sums[key] = (old.$1 + l.value, old.$2 + base.$1);
    }
  }
  return {for (final e in sums.entries) e.key: e.value.$1 / e.value.$2};
}

/// What was used in the last year and is not in the store any more.
List<({String name, String unit, Category category, double amount})> shortages(
  Farm farm,
) {
  final from = DateTime(farm.today.year - 1, farm.today.month, farm.today.day);
  final used = <ItemKey, double>{};
  for (final u in farm.used) {
    if (u.date.isAfter(from)) {
      used[u.key] = (used[u.key] ?? 0) + u.quantity;
    }
  }
  final stock = {for (final s in warehouse(farm.papers, farm.used)) s.key: s};
  return [
    for (final e in used.entries)
      if (e.value - (stock[e.key]?.quantity ?? 0).clamp(0, double.infinity)
          case final lack when lack > 0.001)
        (
          name: stock[e.key]?.name ?? e.key.name,
          unit: e.key.unit,
          category: e.key.category,
          amount: lack,
        ),
  ]..sort((a, b) => a.category.index - b.category.index);
}

class ShoppingPage extends StatelessWidget {
  const ShoppingPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final list = shortages(farm);
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('shop.title')),
        ),
        body: PageBody(
          children: [
            Explain(children: [Text(t('shop.note'))]),
            if (list.isEmpty) Text(t('shop.none')),
            for (final x in list)
              Card(
                child: ListTile(
                  title: Text(x.name),
                  subtitle: Text(t('paper.category.${x.category.name}')),
                  trailing: Text(
                    '${_number(x.amount)} ${t('unit.${x.unit}')}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// Yields of each crop and variety, by season and parcel.
class VarietiesPage extends StatelessWidget {
  const VarietiesPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) {
    final numbers = {for (final p in farm.allParcels) p.id: p.number};
    final groups = <String, List<(Crop, double)>>{};
    for (final c in farm.crops) {
      final y = double.tryParse(c.yieldPerHa.trim().replaceAll(',', '.'));
      if (y == null) continue;
      (groups[c.name] ??= []).add((c, y));
    }
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('variety.title')),
      ),
      body: PageBody(
        children: [
          if (groups.isEmpty) Text(t('variety.none')),
          for (final name in groups.keys.toList()..sort()) ...[
            _head(context, name),
            for (final (c, y)
                in groups[name]!..sort((a, b) => b.$2.compareTo(a.$2)))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  c.variety.isEmpty ? t('variety.unknown') : c.variety,
                ),
                subtitle: Text(
                  '${c.season} · ${t('parcel.title', {'number': c.parts.map((p) => numbers[p.parcelId] ?? '?').join(', ')})}',
                ),
                trailing: Text(
                  '${_number(y)} t/ha',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Sales of the harvest: who owes, at what price, and where a lot came from.
class SalesPage extends StatelessWidget {
  const SalesPage({super.key, required this.farm});

  final Farm farm;

  String get _piorin => farm.dutySettings['piorin'] as String? ?? '';

  /// The crops a sale names on its lines.
  List<Crop> _crops(Paper p) {
    final ids = {for (final l in p.lines) l.cropId};
    return [
      for (final c in farm.crops)
        if (ids.contains(c.id)) c,
    ];
  }

  Future<void> _batch(BuildContext context, Paper p) {
    final crops = _crops(p);
    final ids = {for (final c in crops) c.id};
    final parcels = {
      for (final c in crops)
        for (final part in c.parts) part.parcelId,
    };
    return savePdf(
      context,
      name: 'miedza-partia-${formatDate(p.date)}',
      title: t('batch.title', {'date': formatDate(p.date)}),
      sections: <PdfSection>[
        (
          title: t('batch.sold'),
          header: [t('batch.what'), t('batch.amount'), t('batch.buyer')],
          rows: [
            for (final l in p.lines)
              [
                l.name,
                '${_number(l.quantity)} ${t('unit.${l.unit}')}',
                p.party,
              ],
          ],
        ),
        (
          title: t('batch.from'),
          header: [
            t('duty.folder.parcel'),
            t('spot.pdf.cadastral'),
            t('batch.producer'),
          ],
          rows: [
            for (final x in farm.allParcels)
              if (parcels.contains(x.id)) [x.number, x.cadastralId, _piorin],
          ],
        ),
        ...pdfSections([
          for (final x in farm.treatments.reversed)
            if (ids.contains(x.cropId)) x,
        ], const []),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final done = farm.doneDuties;
      final sales = [
        for (final p in farm.papers)
          if (p.sale) p,
      ];
      final owed = sales
          .where((p) => p.payBy != null && !done.contains('paid-${p.id}'))
          .fold<double>(0, (sum, p) => sum + p.total);
      final potatoes = farm.crops.where(
        (c) =>
            c.season >= farm.today.year - 1 &&
            c.name.toLowerCase().startsWith(t('crops.potato').toLowerCase()),
      );
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('sale.title')),
        ),
        body: PageBody(
          children: [
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: Text(t('sale.add')),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => DocumentForm(farm: farm, sale: true),
                ),
              ),
            ),
            Text(t('sale.hint')),
            if (owed > 0)
              _head(
                context,
                t('sale.owed', {
                  'money': owed.toStringAsFixed(2).replaceAll('.', ','),
                }),
              ),
            for (final p in sales)
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      title: Text(
                        p.lines
                            .map(
                              (l) =>
                                  '${l.name} ${_number(l.quantity)} '
                                  '${t('unit.${l.unit}')}',
                            )
                            .join(', '),
                      ),
                      subtitle: Text(
                        '${formatDate(p.date)} · ${p.party} · '
                        '${p.total.toStringAsFixed(2).replaceAll('.', ',')} zł',
                      ),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => DocumentForm(farm: farm, paper: p),
                        ),
                      ),
                    ),
                    if (p.payBy != null)
                      CheckboxListTile(
                        title: Text(
                          t('sale.paid', {'date': formatDate(p.payBy!)}),
                        ),
                        value: done.contains('paid-${p.id}'),
                        onChanged: (v) => farm.setDone('paid-${p.id}', v!),
                      ),
                    if (_crops(p).isNotEmpty)
                      TextButton.icon(
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: Text(t('batch.make')),
                        onPressed: () => _batch(context, p),
                      ),
                  ],
                ),
              ),
            _head(context, t('sale.prices')),
            if (salePrices(sales).isEmpty) Text(t('sale.prices.none')),
            for (final e in salePrices(sales).entries)
              Text(
                '${e.key.$1}: ${e.value.toStringAsFixed(2).replaceAll('.', ',')} '
                'zł/${t('unit.${e.key.$2}')}',
              ),
            gap,
            Text(t('sale.market')),
            const LinkButton(
              label: 'ZSRIR',
              url: 'https://www.gov.pl/web/rolnictwo/program-zsrir',
            ),
            if (potatoes.isNotEmpty) ...[
              _head(context, t('potato.title')),
              Text(t('potato.text')),
              TextFormField(
                initialValue: _piorin,
                decoration: InputDecoration(labelText: t('potato.number')),
                onChanged: (v) => farm.setDuty('piorin', v.trim()),
              ),
              const LinkButton(
                label: 'PIORiN',
                url: 'https://www.gov.pl/web/piorin/zasady-rejestracji-upraw-i-kontrole-obrotu-ziemniakami-w-polsce',
              ),
            ],
          ],
        ),
      );
    },
  );
}
