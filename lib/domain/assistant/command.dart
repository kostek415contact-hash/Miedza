/// Finds in a sentence which kind of entry the farmer means. [words] maps the
/// kind to the beginnings of words that point at it; the first kind that
/// matches wins, so the narrower ones go first.
String? entryOf(String sentence, Map<String, List<String>> words) {
  final said = sentence.toLowerCase().split(RegExp(r'[\s,.;:!?()]+'));
  for (final kind in words.entries) {
    for (final start in kind.value) {
      if (said.any((w) => w.startsWith(start))) return kind.key;
    }
  }
  return null;
}

List<String> _wordsOf(String sentence) => [
  for (final w in sentence.toLowerCase().split(RegExp(r'[\s,.;:!?()]+')))
    if (w.isNotEmpty) w,
];

/// The day named in a sentence, counted from [today]; null when none is.
/// [words] maps a number of days to the words that mean it.
DateTime? dayOf(String sentence, DateTime today, Map<int, List<String>> words) {
  final said = _wordsOf(sentence);
  for (final day in words.entries) {
    if (said.any(day.value.contains)) {
      return DateTime(today.year, today.month, today.day + day.key);
    }
  }
  return null;
}

/// The number said together with a unit, like "1,5 litra" or "120 kg". A bare
/// number may be a field number, so it is not taken. A unit ending in `*`
/// stands for every word that starts with it.
String? amountOf(String sentence, List<String> units) {
  final found = RegExp(
    r'(?<![\p{L}\d])(\d+(?:[.,]\d+)?)\s*(\p{L}+)',
    unicode: true,
  );
  for (final m in found.allMatches(sentence.toLowerCase())) {
    final word = m[2]!;
    final unit = units.any(
      (u) => u.endsWith('*')
          ? word.startsWith(u.substring(0, u.length - 1))
          : word == u,
    );
    if (unit) return m[1]!.replaceAll('.', ',');
  }
  return null;
}

/// The items whose names are said, the best matching ones only. Endings change
/// with grammar, so the last letters of a word are not compared.
List<T> mentioned<T>(
  String sentence,
  Iterable<T> items,
  String Function(T) name,
) {
  final said = _wordsOf(sentence);
  String stem(String w) => w.substring(
    0,
    w.length > 5
        ? w.length - 2
        : w.length > 3
        ? w.length - 1
        : w.length,
  );
  var best = 0;
  final found = <T>[];
  for (final item in items) {
    final words = _wordsOf(name(item));
    if (words.isEmpty) continue;
    bool heard(String w) => said.any((s) => s.startsWith(stem(w)));
    // the first word has to be there, the further ones only rank
    if (!heard(words.first)) continue;
    final score = words.where(heard).length;
    if (score > best) {
      best = score;
      found.clear();
    }
    if (score == best) found.add(item);
  }
  return found;
}

/// True when the sentence asks about something, with or without the question
/// mark: it starts with one of [starts] or holds one of [anywhere].
bool asksAbout(String sentence, List<String> starts, List<String> anywhere) {
  final said = _wordsOf(sentence);
  return sentence.trim().endsWith('?') ||
      said.isNotEmpty && starts.contains(said.first) ||
      said.any(anywhere.contains);
}
