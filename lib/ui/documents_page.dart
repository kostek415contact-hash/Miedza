import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../domain/accounts.dart';
import '../domain/business.dart';
import '../domain/fertiliser_catalog.dart';
import '../l10n/strings.dart';
import 'document_form.dart';
import 'records_page.dart';
import 'stage.dart';
import 'widgets.dart';

/// Złoty with a comma and two places.
String formatMoney(double v) =>
    '${v.toStringAsFixed(2).replaceAll('.', ',')} zł';

/// A quantity without trailing zeros.
String formatQuantity(double v) {
  var s = v.toStringAsFixed(3);
  s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return s.replaceAll('.', ',');
}

/// Zero for an empty field, null for text which is not a number.
double? amount(String text) {
  if (text.trim().isEmpty) return 0;
  final v = double.tryParse(text.trim().replaceAll(',', '.'));
  return v != null && v >= 0 && v.isFinite ? v : null;
}

String paperTitle(Paper p) => [
  t('paper.kind.${p.kind.name}'),
  if (p.number.isNotEmpty) p.number,
  if (p.party.isNotEmpty) p.party,
].join(' · ');

/// A guess to save tapping; the user can change it.
Category guessCategory(Farm farm, String name) {
  final n = name.trim().toLowerCase();
  if (n.isEmpty) return Category.other;
  // what was chosen for this name before
  for (final p in farm.papers) {
    for (final l in p.lines) {
      if (l.name.trim().toLowerCase() == n) return l.category;
    }
  }
  bool starts(Iterable<String> names) =>
      names.any((x) => x.length > 2 && n.startsWith(x.toLowerCase()));
  if (RegExp(r'olej nap|benzyna|\bon\b|paliwo').hasMatch(n)) {
    return Category.fuel;
  }
  if (starts(knownNames(farm, Category.spray))) return Category.spray;
  if (RegExp(r'saletr|mocznik|polifoska|polidap|nawóz|nawoz|rsm|wapno')
          .hasMatch(n) ||
      starts(farm.fertiliserRegister) ||
      starts([
        for (final f in fertiliserCatalog)
          if (!f.name.startsWith('fertiliser.')) f.name,
      ])) {
    return Category.fertiliser;
  }
  if (RegExp(r'nasion|materiał siewny|kwalifik').hasMatch(n)) {
    return Category.seed;
  }
  if (RegExp(r'pasz|śrut|koncentrat|mieszanka').hasMatch(n)) {
    return Category.feed;
  }
  return Category.other;
}

/// Names the farm already uses, to be picked rather than typed again.
/// The newest line bought or sold under [name], from [party] when possible.
Line? lastLine(Farm farm, String name, String party, {required bool sale}) {
  final n = name.trim().toLowerCase();
  final seller = party.trim().toLowerCase();
  Line? other;
  // papers come newest first
  for (final p in farm.papers) {
    if (p.sale != sale) continue;
    for (final l in p.lines) {
      if (l.name.trim().toLowerCase() != n) continue;
      if (p.party.trim().toLowerCase() == seller) return l;
      other ??= l;
    }
  }
  return other;
}

/// The line to go by when everything from this party has been of one kind.
Line? usualLine(Farm farm, String party, {required bool sale}) {
  final seller = party.trim().toLowerCase();
  if (seller.isEmpty) return null;
  final lines = [
    for (final p in farm.papers)
      if (p.sale == sale && p.party.trim().toLowerCase() == seller) ...p.lines,
  ];
  return lines.map((l) => l.category).toSet().length == 1 ? lines.first : null;
}

List<String> knownNames(Farm farm, Category category) => {
  for (final p in farm.papers)
    for (final l in p.lines)
      if (l.category == category) l.name,
  if (category == Category.spray)
    for (final x in farm.treatments)
      for (final p in x.products) p.name,
  if (category == Category.fertiliser) ...[
    for (final f in farm.fertilisations) f.name,
    ...farm.fertiliserRegister,
  ],
  if (category == Category.seed)
    for (final c in farm.crops) c.name,
}.toList()..sort();

class DocumentsPage extends StatefulWidget {
  const DocumentsPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  var _search = '';

  /// 'all', 'due' or a year.
  var _filter = 'all';

  Farm get farm => widget.farm;

  /// Looked for in the seller, the number, the date and the lines.
  bool _matches(Paper p) => [
    paperTitle(p),
    formatDate(p.date),
    for (final l in p.lines) l.name,
  ].join(' ').toLowerCase().contains(_search.trim().toLowerCase());

  /// What the search leaves on the list, for a spreadsheet.
  Future<void> _export(List<Paper> papers) => saveToFile(
    context,
    'miedza-koszty-${farm.today.toIso8601String().substring(0, 10)}.csv',
    utf8.encode(
      papersCsv(
        papers,
        [for (var i = 1; i <= 11; i++) t('paper.column$i')],
        kind: (k) => t('paper.kind.${k.name}'),
        category: (c) => t('paper.category.${c.name}'),
        unit: (u) => t('unit.$u'),
        crops: {for (final c in farm.crops) c.id: '${c.name} ${c.season}'},
        machines: {for (final m in farm.machines) m.id: m.name},
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final all = farm.papers;
      final papers = [
        for (final p in all)
          if (_matches(p) &&
              switch (_filter) {
                'all' => true,
                'due' => p.payBy != null,
                _ => '${p.date.year}' == _filter,
              })
            p,
      ];
      final years = {for (final p in all) p.date.year}.toList()
        ..sort((a, b) => b.compareTo(a));
      final error = Theme.of(context).colorScheme.tertiary;
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('paper.title')),
        ),
        body: PageBody(
          children: [
            if (all.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final (key, label) in [
                    ('all', t('paper.filter.all')),
                    ('due', t('paper.filter.due')),
                    for (final y in years) ('$y', '$y'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _filter == key,
                      onSelected: (_) => setState(() => _filter = key),
                    ),
                ],
              ),
              gap,
            ],
            if (all.any((p) => p.kind != PaperKind.count)) ...[
              OutlinedButton.icon(
                onPressed: () => _export(papers),
                icon: const Icon(Icons.download),
                label: Text(t('paper.export')),
              ),
              gap,
            ],
            if (all.isEmpty)
              Text(t('paper.empty'), textAlign: TextAlign.center)
            else ...[
              TextField(
                onChanged: (v) => setState(() => _search = v),
                decoration: InputDecoration(
                  labelText: t('paper.search'),
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
              gap,
            ],
            for (final p in papers)
              Card(
                shape: p.payBy == null
                    ? null
                    : RoundedRectangleBorder(
                        side: BorderSide(color: error, width: 2.5),
                        borderRadius: BorderRadius.circular(16),
                      ),
                child: ListTile(
                  leading: Icon(
                    p.kind == PaperKind.count
                        ? Icons.inventory_2_outlined
                        : p.sale
                        ? Icons.south_west
                        : Icons.receipt_long,
                  ),
                  title: Text(paperTitle(p)),
                  subtitle: Text(
                    [
                      formatDate(p.date),
                      if (p.payBy case final day?)
                        t('paper.pay_until', {'date': formatDate(day)}),
                      p.lines.map((l) => l.name).join(', '),
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: p.kind == PaperKind.count
                      ? null
                      : Text(
                          '${p.sale ? '+' : '−'}${formatMoney(p.total)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                  onTap: () => openPaper(context, farm, p),
                ),
              ),
          ],
        ),
        bottomNavigationBar: FormFooter(
          label: farm.can('document') ? t('paper.add') : null,
          onPressed: () => openPaper(context, farm),
          back: Navigator.canPop(context),
        ),
      );
    },
  );
}

void openPaper(BuildContext context, Farm farm, [Paper? paper]) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DocumentForm(farm: farm, paper: paper),
      ),
    );
