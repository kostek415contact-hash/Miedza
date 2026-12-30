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
