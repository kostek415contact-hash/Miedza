/// Codes on packages and what a photographed label names.
library;

/// Whether the last digit of an EAN-8, UPC-A, EAN-13 or GTIN-14 fits the rest.
bool validCode(String code) {
  if (!RegExp(r'^(\d{8}|\d{12,14})$').hasMatch(code)) return false;
  var sum = 0;
  for (var i = code.length - 2, n = 0; i >= 0; i--, n++) {
    sum += int.parse(code[i]) * (n.isEven ? 3 : 1);
  }
  return (10 - sum % 10) % 10 == int.parse(code[code.length - 1]);
}

/// The number a product is known by, out of what a scanner read. A GS1 code
/// with a batch and a date in it keeps only the product number; the same
/// package reads alike from a bar code and from a data matrix.
String productCode(String read) {
  var text = read.trim().replaceAll(RegExp('[\u001d\u00e8]'), '');
  if (text.startsWith(']d2') || text.startsWith(']C1')) {
    text = text.substring(3);
  }
  final gs1 = RegExp(r'^(?:\(01\)|01)(\d{14})').firstMatch(text);
  if (gs1 != null && validCode(gs1[1]!)) text = gs1[1]!;
  // a 14 digit number with a leading zero is the 13 digit one
  if (text.length == 14 && text.startsWith('0') && validCode(text)) {
    text = text.substring(1);
  }
  return text;
}

String _fold(String s) {
  const from = 'ąćęłńóśźż', to = 'acelnoszz';
  final out = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = from.indexOf(c);
    out.write(i < 0 ? c : to[i]);
  }
  return out.toString().replaceAll(RegExp('[^a-z0-9]+'), ' ').trim();
}

/// The known names which stand as whole words in the text of a label, the
/// longest first.
List<String> namesIn(String label, Iterable<String> known, {int max = 5}) {
  final text = ' ${_fold(label)} ';
  final found = <String>{
    for (final name in known)
      if (_fold(name) case final f when f.length >= 4 && text.contains(' $f '))
        name,
  }.toList()..sort((a, b) => b.length.compareTo(a.length));
  return found.take(max).toList();
}

/// The size of a package written on a label, e.g. "5 l" or "600 kg".
(double, String)? packageSize(String label) {
  (double, String)? best;
  for (final m in RegExp(
    r'(?<![\d/,.])(\d{1,4}(?:[.,]\d{1,3})?)\s*(kg|ml|l|g)(?![\w/])',
    caseSensitive: false,
  ).allMatches(label)) {
    final value = double.parse(m[1]!.replaceAll(',', '.'));
    final unit = m[2]!.toLowerCase();
    double base(double v, String u) => u == 'g' || u == 'ml' ? v / 1000 : v;
    // doses are small, the package is the largest amount on the label
    if (value > 0 &&
        (best == null || base(value, unit) > base(best.$1, best.$2))) {
      best = (value, unit);
    }
  }
  return best;
}
