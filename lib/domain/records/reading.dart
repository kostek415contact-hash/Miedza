/// Turning an invoice (a KSeF file, or text read from a picture or a PDF) into
/// the fields of a document. What comes out is a draft to be checked.
library;

import 'package:xml/xml.dart';

typedef ReadLine = ({String name, double quantity, String unit, double value});

class Reading {
  const Reading({
    this.date,
    this.number = '',
    this.party = '',
    this.total,
    this.lines = const [],
    this.currency = '',
    this.converted = false,
    this.kind = '',
  });

  final DateTime? date;
  final String number, party;

  /// Gross, in złoty.
  final double? total;
  final List<ReadLine> lines;

  /// Empty for złoty. Amounts of another currency are [converted] with the
  /// rates of the invoice, or else left out.
  final String currency;
  final bool converted;

  /// `RodzajFaktury` of KSeF: VAT, KOR, ZAL, ROZ, UPR…
  final String kind;

  bool get empty =>
      date == null &&
      number.isEmpty &&
      party.isEmpty &&
      total == null &&
      lines.isEmpty;
}

/// Invoice units as written, in those of the warehouse.
String? unitOf(String text) =>
    switch (text.toLowerCase().replaceAll('.', '').trim()) {
      'kg' => 'kg',
      't' || 'tona' || 'tony' || 'ton' => 't',
      'g' => 'g',
      'l' || 'litr' || 'litry' || 'ltr' || 'dm3' => 'l',
      'ml' => 'ml',
      'szt' || 'op' || 'opak' || 'worek' || 'but' => 'pcs',
      _ => null,
    };

/// "1 234,56", "1.234,56" and "1234.56".
double? money(String text) {
  var s = text.replaceAll(
    RegExp(r'[\s\u00A0]|zł|PLN', caseSensitive: false),
    '',
  );
  if (s.contains(',')) s = s.replaceAll('.', '').replaceAll(',', '.');
  return double.tryParse(s);
}

double _round(double v) => (v * 100).round() / 100;

/// A structured invoice of KSeF, schema FA. Null when the file is not one.
Reading? parseKsef(String source) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(source);
  } on XmlException {
    return null;
  }
  Iterable<XmlElement> all(XmlNode from, String name) =>
      from.descendantElements.where((e) => e.localName == name);
  String text(XmlNode from, String name) =>
      all(from, name).firstOrNull?.innerText.trim() ?? '';
  double? number(XmlNode from, String name) =>
      double.tryParse(text(from, name));

  final root = doc.rootElement;
  final fa = root.childElements.where((e) => e.localName == 'Fa').firstOrNull;
  if (root.localName != 'Faktura' || fa == null) return null;
  final seller = all(root, 'Podmiot1').firstOrNull;
  final kind = text(fa, 'RodzajFaktury');
  var currency = text(fa, 'KodWaluty');
  if (currency == 'PLN') currency = '';
  final rows = [
    for (final row in all(fa, 'FaWiersz'))
      if (text(row, 'P_7').isNotEmpty) row,
  ];
  // the amounts stay in the foreign currency unless every row has its rate
  final converted =
      currency.isNotEmpty &&
      rows.isNotEmpty &&
      rows.every((row) => number(row, 'KursWaluty') != null);
  final unknown = currency.isNotEmpty && !converted;

  // A correction may give a row twice, before and after: only the difference
  // counts. Other invoices keep every row.
  final correction = kind.startsWith('KOR');
  final found =
      <Object, ({String name, double quantity, String unit, double value})>{};
  for (final (i, row) in rows.indexed) {
    final name = text(row, 'P_7');
    final sign = text(row, 'StanPrzed') == '1' ? -1 : 1;
    final unit = unitOf(text(row, 'P_8A')) ?? 'pcs';
    // gross when given, else net with the rate added
    final rate = double.tryParse(text(row, 'P_12')) ?? 0;
    final net = number(row, 'P_11');
    var value =
        number(row, 'P_11A') ?? (net == null ? 0 : net * (1 + rate / 100));
    if (converted) value *= number(row, 'KursWaluty')!;
    if (unknown) value = 0;
    final key = correction ? (name, unit) : i;
    final before = found[key];
    found[key] = (
      name: name,
      quantity: (before?.quantity ?? 0) + sign * (number(row, 'P_8B') ?? 0),
      unit: unit,
      value: (before?.value ?? 0) + sign * value,
    );
  }
  final lines = <ReadLine>[
    for (final l in found.values)
      // a row which the correction did not change
      if (!correction || l.quantity != 0 || _round(l.value) != 0)
        (
          name: l.name,
          quantity: l.quantity,
          unit: l.unit,
          value: _round(l.value),
        ),
  ];
  double? total = number(fa, 'P_15');
  if (unknown) total = null;
  if (converted) total = _round(lines.fold(0, (sum, l) => sum + l.value));
  // a simplified invoice may name the goods and give only the total
  if (lines.length == 1 && lines.single.value == 0 && total != null) {
    final l = lines.single;
    lines[0] = (name: l.name, quantity: l.quantity, unit: l.unit, value: total);
  }
  return Reading(
    date: DateTime.tryParse(text(fa, 'P_1')),
    number: text(fa, 'P_2'),
    party: seller == null ? '' : text(seller, 'Nazwa'),
    total: total,
    lines: lines,
    currency: currency,
    converted: converted,
    kind: kind,
  );
}

const _amount = r'\d{1,3}(?:[ .\u00A0]\d{3})*[,.]\d{2}|\d+[,.]\d{2}';
const _money = '($_amount)';

// "SZT" comes out of a scanner also as "$ZT" or "5ZT"
const _units = r'([s$5]zt|sztuk|kg|ton|t|litr|ltr|ml|l|g|opak|opk|op|worek)';
const _count = r'(\d{1,5}(?:[.,]\d{1,3})?)';

/// A till receipt: quantity, unit, times, price.
final _times = RegExp(
  '(?<![\\d.,])$_count\\s*$_units\\.?\\s*[*x×«=•·]\\s*$_money',
  caseSensitive: false,
);

/// Most tills leave the unit out: "2 x3,49", "1.000*4,99".
final _plainTimes = RegExp(
  '(?<![\\d.,a-z])$_count\\s*[*x×]\\s*$_money',
  caseSensitive: false,
);

/// Columns without the times sign: name, quantity, price, value.
final _columns = RegExp(
  '^(.*?\\S)\\s+$_count\\s+$_money\\s+$_money\\s*[A-G]?\$',
);

/// The letter of the tax rate which tills print after a name.
final _rateLetter = RegExp(r'\s+[A-G]$');

/// An invoice: name, unit and quantity in either order, price, the rest.
final _unitQty = RegExp(
  '^(.*?\\S)\\s+$_units\\.?\\s+$_count\\s+$_money(.*)\$',
  caseSensitive: false,
);
final _qtyUnit = RegExp(
  '^(.*?\\S)\\s+$_count\\s*$_units\\.?\\s+$_money(.*)\$',
  caseSensitive: false,
);

// the letter of the tax rate after an amount is sometimes read as a digit
const _tax = r'\s*[A-G48]?';
final _onlyTotal = RegExp('^$_money$_tax\$');
final _trailing = RegExp('$_money$_tax\\s*\$');
final _start = RegExp(r'P\wRAG[O0]N|F[I1L]SK\wLN', caseSensitive: false);
final _end = RegExp(
  r'^(sprzeda[żz]\s+opod|suma\b|razem\b|do\s+zap[łl]aty|kwota\s+ptu)',
  caseSensitive: false,
);
final _discount = RegExp(r'^(rabat|upust|opust)\b', caseSensitive: false);

/// Rows of the heading of a paper, which are never a part of a name.
final _heading = RegExp(
  r'faktura|rachunek|paragon|sprzedawca|nabywca|\bnip\b|\bul\.|\blp\b|'
  r'nazwa|ilo[śs][ćc]|data|:|\d{2}-\d{3}',
  caseSensitive: false,
);

double _number(String s) => double.parse(s.replaceAll(',', '.'));

String _cleanName(String s) => s
    .replaceFirst(RegExp(r'^\s*\d{1,3}[.)]?\s+(?=\D)'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

typedef _Item = ({
  String name,
  String unit,
  double quantity,
  double price,
  double value,
});

/// The value with tax, when the row shows the rate and both amounts.
double? _gross(String rest, double net) {
  final rate = RegExp(r'\b(5|8|23)\s*%').firstMatch(rest);
  if (rate == null) return null;
  final wanted = net * (1 + int.parse(rate[1]!) / 100);
  for (final m in RegExp(_amount).allMatches(rest)) {
    final v = money(m[0]!);
    if (v != null && (v - wanted).abs() <= 0.02) return v;
  }
  return _round(wanted);
}

/// A row of an invoice. "l 2,00 290,00" and "100 l 2,00" look alike, so the
/// layout wins in which quantity times price gives an amount further on.
_Item? _invoiceItem(String row, List<String> pending) {
  _Item? first;
  for (final (pattern, qty, unit) in [(_unitQty, 3, 2), (_qtyUnit, 2, 3)]) {
    final match = pattern.firstMatch(row);
    if (match == null) continue;
    final quantity = _number(match[qty]!);
    final price = money(match[4]!)!;
    final rest = match[5]!;
    final computed = _round(quantity * price);
    final name = _cleanName([...pending, _cleanName(match[1]!)].join(' '));
    _Item item(double value) => (
      name: name,
      unit: unitOf(match[unit]!) ?? 'pcs',
      quantity: quantity,
      price: price,
      value: value,
    );
    for (final m in RegExp(_amount).allMatches(rest)) {
      final v = money(m[0]!)!;
      if ((v - computed).abs() <= 0.02) return item(_gross(rest, v) ?? v);
    }
    final last = RegExp(_amount).allMatches(rest).lastOrNull;
    first ??= item(last == null ? computed : money(last[0]!)!);
  }
  return first;
}

/// The bought things of a paper, from rows standing top to bottom.
List<ReadLine> _items(List<String> rows) {
  final header = rows.indexWhere(_start.hasMatch);
  final items = <_Item>[];
  final pending = <String>[];
  for (var i = header + 1; i < rows.length; i++) {
    final row = rows[i];
    if (_end.hasMatch(row)) break;

    // a discount stands under the line it lowers
    if (_discount.hasMatch(row)) {
      final amounts = RegExp(_money).allMatches(row);
      if (amounts.isNotEmpty && items.isNotEmpty) {
        final minus = RegExp('-\\s*$_money').firstMatch(row);
        final off = money(minus?[1] ?? amounts.first[1]!)!;
        final l = items.last;
        items.last = (
          name: l.name,
          unit: l.unit,
          quantity: l.quantity,
          price: l.price,
          value: _round(l.value - off),
        );
      }
      pending.clear();
      continue;
    }

    final withUnit = _times.firstMatch(row);
    final times = withUnit ?? _plainTimes.firstMatch(row);
    if (times != null) {
      final name = _cleanName(
        [...pending, row.substring(0, times.start)].join(' '),
      ).replaceFirst(_rateLetter, '');
      var value = _trailing.firstMatch(row.substring(times.end))?[1];
      // the value may stand alone on the next row
      if (value == null && i + 1 < rows.length) {
        value = _onlyTotal.firstMatch(rows[i + 1])?[1];
        if (value != null) i++;
      }
      final quantity = _number(times[1]!);
      final price = money(times[withUnit == null ? 2 : 3]!)!;
      pending.clear();
      items.add((
        name: name,
        unit: withUnit == null ? 'pcs' : unitOf(times[2]!) ?? 'pcs',
        quantity: quantity,
        price: price,
        value: value == null ? _round(quantity * price) : money(value)!,
      ));
      continue;
    }

    final invoice = _invoiceItem(row, pending);
    if (invoice != null) {
      pending.clear();
      items.add(invoice);
      continue;
    }
    // only on a till receipt, and only when the numbers agree
    final columns = header < 0 ? null : _columns.firstMatch(row);
    if (columns != null) {
      final quantity = _number(columns[2]!);
      final price = money(columns[3]!)!, value = money(columns[4]!)!;
      if ((_round(quantity * price) - value).abs() <= 0.02) {
        final name = _cleanName([...pending, columns[1]!].join(' '));
        pending.clear();
        items.add((
          name: name.replaceFirst(_rateLetter, ''),
          unit: 'pcs',
          quantity: quantity,
          price: price,
          value: value,
        ));
        continue;
      }
    }
    if (_onlyTotal.hasMatch(row) || _heading.hasMatch(row)) {
      pending.clear();
      continue;
    }
    // a long name takes the rows above its numbers
    pending.add(row);
    if (pending.length > 2) pending.removeAt(0);
  }
  return [
    for (final l in items)
      if (l.name.isNotEmpty)
        (name: l.name, unit: l.unit, quantity: l.quantity, value: l.value),
  ];
}

final _day = RegExp(r'\b(\d{1,2})[./-](\d{1,2})[./-](20\d\d)\b');
final _isoDay = RegExp(r'\b(20\d\d)-(\d\d)-(\d\d)\b');

DateTime? _dateIn(String row) {
  DateTime? make(int y, int m, int d) =>
      m < 1 || m > 12 || d < 1 || d > 31 ? null : DateTime(y, m, d);
  if (_isoDay.firstMatch(row) case final m?) {
    return make(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }
  if (_day.firstMatch(row) case final m?) {
    return make(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
  }
  return null;
}

/// Rows of text as they stand on the paper, top to bottom.
Reading parseText(List<String> source) {
  final rows = [
    for (final r in source)
      if (r.trim().isNotEmpty) r.trim(),
  ];
  DateTime? date;
  var number = '', party = '';
  double? total;
  final invoiceNumber = RegExp(
    r'(?:faktura|rachunek)[^\n]*?\b(?:nr|numer)\b\.?\s*:?\s*([A-Z0-9][A-Z0-9/\-_.]+)',
    caseSensitive: false,
  );
  final totalWords = RegExp(
    r'do zap[łl]aty|razem|suma|nale[żz]no[śs][ćc]',
    caseSensitive: false,
  );
  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    final found = _dateIn(row);
    // the date of issue wins over the first date met
    if (found != null &&
        (date == null || row.toLowerCase().contains('wystaw'))) {
      date = found;
    }
    if (number.isEmpty) number = invoiceNumber.firstMatch(row)?[1] ?? '';
    if (party.isEmpty && row.toLowerCase().startsWith('sprzedawca')) {
      final after = row.substring(10).replaceFirst(RegExp(r'^\s*:?\s*'), '');
      party = after.isNotEmpty && !after.toLowerCase().startsWith('nabywca')
          ? after
          : i + 1 < rows.length
          ? rows[i + 1]
          : '';
    }
    if (totalWords.hasMatch(row)) {
      // the largest amount of such rows is the gross total
      for (final m in RegExp(_amount).allMatches(row)) {
        final v = money(m[0]!);
        if (v != null && (total == null || v > total)) total = v;
      }
    }
  }
  // on a till receipt the shop stands at the top
  final header = rows.indexWhere(_start.hasMatch);
  if (party.isEmpty && header > 0) {
    party =
        rows
            .take(header)
            .where(
              (r) => !_heading.hasMatch(r) && RegExp('[A-Za-z]{3}').hasMatch(r),
            )
            .firstOrNull ??
        '';
  }
  return Reading(
    date: date,
    number: number,
    party: party,
    total: total,
    lines: _withTax(_items(rows), total),
  );
}

/// Lines given without tax are brought to what was paid.
List<ReadLine> _withTax(List<ReadLine> lines, double? total) {
  final sum = lines.fold(0.0, (s, l) => s + l.value);
  if (total == null || sum <= 0) return lines;
  for (final rate in const [1.05, 1.08, 1.23]) {
    if ((total - sum * rate).abs() <= 0.02 * lines.length) {
      return [
        for (final l in lines)
          (
            name: l.name,
            unit: l.unit,
            quantity: l.quantity,
            value: _round(l.value * rate),
          ),
      ];
    }
  }
  return lines;
}
