/// The warehouse and what a crop cost and earned, both worked out from the
/// invoices and from what was recorded as used.
library;

import '../office/business.dart';
import '../records/export.dart';
import '../records/field_work.dart';
import '../animals/herd.dart';
import '../fields/models.dart';
import '../records/other_use.dart';
import '../records/treatment.dart';

/// Something taken from the warehouse.
typedef Use = ({ItemKey key, double quantity, DateTime date, String cropId});

/// The amounts used by the records, in the units of the warehouse. A dose the
/// app cannot turn into kilograms or litres (a concentration, say) is left out.
List<Use> uses({
  required Iterable<Treatment> treatments,
  required Iterable<Fertilisation> fertilisations,
  required Iterable<OtherUse> otherUses,
  required Iterable<Work> works,
  required Iterable<Crop> crops,
  Iterable<Treating> treatings = const [],
  Iterable<Feeding> feedings = const [],
}) {
  final out = <Use>[];
  void add(
    Category category,
    String name,
    double? quantity,
    String unit,
    DateTime date,
    String cropId,
  ) {
    if (quantity == null || quantity <= 0) return;
    final base = toBase(quantity, unit);
    if (base == null) return;
    out.add((
      key: itemKey(category, name, base.$2),
      quantity: base.$1,
      date: date,
      cropId: cropId,
    ));
  }

  /// "l/ha" over [area] is so many litres.
  void perHectare(
    Category category,
    String name,
    String dose,
    String unit,
    Ares area,
    DateTime date,
    String cropId,
  ) {
    if (!unit.endsWith('/ha')) return;
    final d = positive(dose);
    add(
      category,
      name,
      d == null ? null : d * area / 100,
      unit.substring(0, unit.length - 3),
      date,
      cropId,
    );
  }

  for (final x in treatings) {
    add(Category.medicine, x.drug, x.amount, x.unit, x.date, '');
  }
  for (final f in feedings) {
    add(Category.feed, f.name, f.quantity, f.unit, f.date, '');
  }
  for (final t in treatments) {
    for (final p in t.products) {
      perHectare(
        Category.spray,
        p.name,
        p.dose,
        p.unit,
        t.area,
        t.date,
        t.cropId,
      );
    }
  }
  for (final f in fertilisations) {
    perHectare(
      Category.fertiliser,
      f.name,
      f.dose,
      f.type.unit,
      f.area,
      f.date,
      f.cropId,
    );
  }
  for (final u in otherUses) {
    add(
      Category.spray,
      u.name,
      positive(u.quantity),
      u.quantityUnit,
      u.date,
      '',
    );
  }
  final byId = {for (final c in crops) c.id: c};
  for (final w in works) {
    final crop = byId[w.cropId];
    if (!w.done || w.kind != WorkKind.sowing || crop == null) continue;
    perHectare(
      Category.seed,
      crop.name,
      w.rate,
      'kg/ha',
      crop.area,
      w.date,
      w.cropId,
    );
  }
  return out;
}

class Stock {
  Stock(this.key, this.name);

  final ItemKey key;

  /// As first written on a paper or in a record.
  String name;

  double bought = 0, used = 0, quantity = 0;

  /// Money and amount of the purchases which state a price.
  double _paid = 0, _priced = 0;

  /// Złoty per unit, averaged over what was bought.
  double? get price => _priced > 0 ? _paid / _priced : null;
  double get value => quantity > 0 ? quantity * (price ?? 0) : 0;
}

/// What should be in store: the last count, or nothing, plus what was bought
/// since and less what was used since. Use from before the first paper of an
/// item is not counted: the stock was not being followed then.
List<Stock> warehouse(Iterable<Paper> papers, Iterable<Use> used) {
  final items = <ItemKey, Stock>{};
  final moves = <ItemKey, List<(DateTime, bool, double)>>{};
  for (final p in papers) {
    for (final l in p.lines) {
      final base = toBase(l.quantity, l.unit);
      if (p.sale || !l.category.stocked || base == null) continue;
      final key = itemKey(l.category, l.name, base.$2);
      final item = items[key] ??= Stock(key, l.name.trim());
      final isCount = p.kind == PaperKind.count;
      (moves[key] ??= []).add((p.date, isCount, base.$1));
      if (isCount) continue;
      item.bought += base.$1;
      if (l.value > 0 && base.$1 > 0) {
        item
          .._paid += l.value
          .._priced += base.$1;
      }
    }
  }
  for (final MapEntry(:key, value: item) in items.entries) {
    final list = moves[key]!..sort((a, b) => a.$1.compareTo(b.$1));
    final counts = list.where((m) => m.$2);
    final count = counts.isEmpty ? null : counts.last;
    final since = count?.$1 ?? list.first.$1;
    var q = count?.$3 ?? 0.0;
    for (final (date, isCount, amount) in list) {
      // a purchase on the day of a count is taken as part of it
      if (!isCount && (count == null || date.isAfter(count.$1))) q += amount;
    }
    for (final u in used) {
      if (u.key != key) continue;
      final after = count == null
          ? !u.date.isBefore(since)
          : u.date.isAfter(since);
      if (!after) continue;
      item.used += u.quantity;
      q -= u.quantity;
    }
    item.quantity = q;
  }
  return items.values.toList()..sort((a, b) {
    final byKind = a.key.category.index - b.key.category.index;
    return byKind != 0 ? byKind : a.key.name.compareTo(b.key.name);
  });
}

/// How a record of [cropId] is shared among the crops of today: after a split
/// by area, so that nothing is counted twice.
Map<String, double> shares(String cropId, Iterable<Crop> crops) {
  final heirs = [
    for (final c in crops)
      if (c.id == cropId || c.origin.contains(cropId)) c,
  ];
  final area = heirs.fold(0, (sum, c) => sum + c.area);
  return {
    for (final c in heirs) c.id: area == 0 ? 1 / heirs.length : c.area / area,
  };
}

class CropResult {
  double material = 0, direct = 0, income = 0;

  /// Materials used on the crop for which no price is known.
  final unpriced = <String>{};

  double get result => income - material - direct;
}

/// Results by crop id.
Map<String, CropResult> cropResults({
  required Iterable<Crop> crops,
  required Iterable<Paper> papers,
  required Iterable<Use> used,
}) {
  final out = {for (final c in crops) c.id: CropResult()};
  final prices = {for (final s in warehouse(papers, used)) s.key: s};
  for (final u in used) {
    final item = prices[u.key];
    for (final MapEntry(key: id, value: part) in shares(
      u.cropId,
      crops,
    ).entries) {
      final price = item?.price;
      if (price == null) {
        out[id]!.unpriced.add(item?.name ?? u.key.name);
      } else {
        out[id]!.material += u.quantity * price * part;
      }
    }
  }
  for (final p in papers) {
    if (p.kind == PaperKind.count) continue;
    for (final l in p.lines) {
      // bought materials reach the crop through their use
      if (!p.sale && l.category.usedByRecords) continue;
      for (final MapEntry(key: id, value: part) in shares(
        l.cropId,
        crops,
      ).entries) {
        if (p.sale) {
          out[id]!.income += l.value * part;
        } else {
          out[id]!.direct += l.value * part;
        }
      }
    }
  }
  return out;
}

/// Money in and out in one calendar year, and the spending by category.
({double income, double spending, Map<Category, double> byCategory}) yearTotals(
  Iterable<Paper> papers,
  int year,
) {
  var income = 0.0, spending = 0.0;
  final by = <Category, double>{};
  for (final p in papers) {
    if (p.kind == PaperKind.count || p.date.year != year) continue;
    if (p.sale) {
      income += p.total;
      continue;
    }
    for (final l in p.lines) {
      spending += l.value;
      by[l.category] = (by[l.category] ?? 0) + l.value;
    }
  }
  return (income: income, spending: spending, byCategory: by);
}

String _csv(List<List<String>> rows) =>
    '\uFEFF${rows.map((l) => '${l.map(csvCell).join(';')}\r\n').join()}';

/// A comma for the decimal point, as the Polish spreadsheet expects.
String _number(double v) => v.toStringAsFixed(2).replaceAll('.', ',');

/// A row for every line of every invoice and receipt, oldest first. A spending
/// is below zero, so that a column can be summed.
String papersCsv(
  Iterable<Paper> papers,
  List<String> header, {
  required String Function(PaperKind) kind,
  required String Function(Category) category,
  required String Function(String) unit,
  required Map<String, String> crops,
  required Map<String, String> machines,
}) {
  final sorted = [
    for (final p in papers)
      if (p.kind != PaperKind.count) p,
  ]..sort((a, b) => a.date.compareTo(b.date));
  return _csv([
    header,
    for (final p in sorted)
      for (final l in p.lines)
        [
          p.date.toIso8601String().substring(0, 10),
          kind(p.kind),
          p.number,
          p.party,
          l.name,
          category(l.category),
          l.quantity == 0 ? '' : '${l.quantity}'.replaceAll('.', ','),
          l.quantity == 0 ? '' : unit(l.unit),
          // a minus written by the app is not a formula to be quoted
          _number(p.sale ? l.value : -l.value),
          crops[l.cropId] ?? '',
          machines[l.machineId] ?? '',
        ],
  ]).replaceAll(RegExp(r";'-(?=\d)"), ';-');
}

/// The result of every crop: name, hectares, income, materials, direct costs,
/// result and result per hectare.
String resultsCsv(
  Iterable<Crop> crops,
  Map<String, CropResult> results,
  List<String> header,
) => _csv([
  header,
  for (final c in crops)
    if (results[c.id] case final r?)
      [
        [c.plotLabel, c.name].where((s) => s.isNotEmpty).join(' '),
        formatHectares(c.area),
        _number(r.income),
        _number(r.material),
        _number(r.direct),
        _number(r.result),
        c.area == 0 ? '' : _number(r.result * 100 / c.area),
      ],
]).replaceAll(RegExp(r";'-(?=\d)"), ';-');
