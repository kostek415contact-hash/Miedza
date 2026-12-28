/// What a label says about the pre-harvest interval of one crop.
typedef PreHarvest = ({int? days, String excerpt});

final _start = RegExp(
  r'do dnia zbioru[^:]{0,80}\(\s*okres\s+karencji\s*\)\s*:?',
  caseSensitive: false,
);
final _end = RegExp(r'Okres od |Okres po |NASTĘPSTWO');
final _value = RegExp(
  r'(\d+)\s*(?:dni|dzień)|nie dotyczy|określa termin[^,.;]*(?:BBCH\s*\d+)?',
  caseSensitive: false,
);
final _pageHeader = RegExp(r'^\s*Etykieta środka.*$', multiLine: true);

bool _lists(String crops, String crop) => crops
    .toLowerCase()
    .split(RegExp(r'[,;()–:.]| - | i | oraz '))
    .map((item) => item.trim())
    .any(
      (item) =>
          item == crop ||
          // "żyto" also means "żyto ozime"
          (item.isNotEmpty && !item.contains(' ') && crop.startsWith('$item ')),
    );

/// Looks for [crop] in the pre-harvest section of the text of a label. Null
/// when the text has no such section. [PreHarvest.days] stays null unless the
/// crop is listed with a number of days; the excerpt lets the user check it.
PreHarvest? parsePreHarvest(String label, String crop) {
  final text = label
      .replaceAll(_pageHeader, ' ')
      .replaceAll(RegExp(r'\s+'), ' ');
  final start = _start.firstMatch(text);
  if (start == null) return null;
  var section = text.substring(start.end);
  final end = _end.firstMatch(section);
  if (end != null) section = section.substring(0, end.start);
  if (section.length > 1500) section = section.substring(0, 1500);
  section = section.trim();

  final wanted = crop.trim().toLowerCase();
  int? days;
  String? found;
  var from = 0;
  for (final m in _value.allMatches(section)) {
    final crops = section.substring(from, m.start);
    from = m.end;
    if (!_lists(crops, wanted)) continue;
    final n = m[1] == null ? null : int.parse(m[1]!);
    if (found == null || (n != null && (days == null || n > days))) {
      found = section
          .substring(m.start - crops.length, m.end)
          .replaceFirst(RegExp(r'^[\s,;.–-]+'), '');
      days = n ?? days;
    }
  }
  final excerpt = found ?? section;
  return (
    days: days,
    excerpt: excerpt.length > 300 ? '${excerpt.substring(0, 300)}…' : excerpt,
  );
}
