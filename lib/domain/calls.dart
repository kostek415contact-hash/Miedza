/// Application calls read from the ARiMR schedule.
class Call {
  const Call(this.code, this.name, this.opens, this.closes);

  factory Call.fromJson(Map<String, Object?> j) => Call(
    j['code'] as String,
    j['name'] as String,
    DateTime.parse(j['opens'] as String),
    DateTime.parse(j['closes'] as String),
  );

  final String code, name;
  final DateTime opens, closes;

  String get id => '$code|$name';

  /// Direct payments and eco-schemes: the yearly area application.
  bool get areaPayment =>
      RegExp(r'^I\.[1-5](\.|$)').hasMatch(code) && opens.month == 3;

  /// Calls for advisers and for the administration are of no use to a farm.
  bool get forFarms =>
      !code.startsWith('Schemat') &&
      !name.contains('doradcz') &&
      !name.contains('KSOW');

  Map<String, Object?> toJson() => {
    'code': code,
    'name': name,
    'opens': opens.toIso8601String(),
    'closes': closes.toIso8601String(),
  };
}

const _months = [
  'stycznia',
  'lutego',
  'marca',
  'kwietnia',
  'maja',
  'czerwca',
  'lipca',
  'sierpnia',
  'września',
  'wrzesnia', // as misspelt in some issues
  'października',
  'listopada',
  'grudnia',
];

final _date = '(\\d{1,2}) (${_months.join('|')}) (\\d{4})';

DateTime _read(String day, String month, String year) {
  var m = _months.indexOf(month);
  if (m > 8) m--;
  return DateTime(int.parse(year), m + 1, int.parse(day));
}

/// The calls that have an end date, from the text of the "limits and dates"
/// table. Continuous calls have nothing to keep and are left out. Throws when
/// nothing can be read, so that a changed layout is never taken for "no calls".
List<Call> parseCalls(String text) {
  // a row ends with: limit, opening date, closing date or "continuous"
  final end = RegExp(
    '(?:^|\\s)\\d{1,3}(?: \\d{3})*,\\d{2} +(?:$_date|\\p{L}+ \\d{4}) +'
    '(?:$_date|nabór ciągły)\\s*\$',
    unicode: true,
  );
  final code = RegExp(
    r'^(?:\d+\. *)?(I\.\d+(?:\.\d+)*|Schemat [IVX]+)\s+',
    multiLine: true,
  );
  final out = <Call>[];
  var rows = 0;
  var buffer = '';
  for (final line in text.split('\n')) {
    buffer = buffer.isEmpty ? line.trim() : '$buffer\n${line.trim()}';
    final m = end.firstMatch(buffer);
    if (m == null) continue;
    final before = buffer.substring(0, m.start).trim();
    buffer = '';
    rows++;
    if (m[4] == null || m[1] == null) continue;
    final found = code.allMatches(before).lastOrNull;
    final name = found == null
        ? before.split('\n').last
        : before.substring(found.end);
    out.add(
      Call(
        found?[1] ?? '',
        name.replaceAll(RegExp(r'\s+'), ' ').trim(),
        _read(m[1]!, m[2]!, m[3]!),
        _read(m[4]!, m[5]!, m[6]!),
      ),
    );
  }
  if (rows == 0 || out.isEmpty) {
    throw const FormatException('Nie rozpoznano tabeli harmonogramu');
  }
  return out;
}

/// The newest "limits and dates" file on the ARiMR schedule page.
Uri? findSchedule(String html, String page) {
  final links = RegExp(
    r'<a\b[^>]*?href="([^"]*/attachment/[^"]+)"[^>]*>(.*?)</a>',
    dotAll: true,
  );
  final title = RegExp(
    r'limity[- _]terminy[ _](\d{4})[ _]*(IV|III|II|I)?',
    caseSensitive: false,
  );
  String? found;
  var newest = -1;
  for (final a in links.allMatches(html)) {
    final m = title.firstMatch(
      a[2]!.replaceAll(RegExp(r'<[^>]*>|&nbsp;|\s+'), ' '),
    );
    if (m == null) continue;
    final quarter = const [
      'I',
      'II',
      'III',
      'IV',
    ].indexOf((m[2] ?? '').toUpperCase());
    final age = int.parse(m[1]!) * 10 + quarter + 1;
    if (age > newest) {
      newest = age;
      found = a[1];
    }
  }
  return found == null ? null : Uri.parse(page).resolve(found);
}
