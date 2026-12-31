import '../fields/models.dart';

/// Distinct non-empty values, the most frequent first.
List<String> suggestions(Iterable<String> values) {
  final count = <String, int>{};
  for (final v in values) {
    if (v.isNotEmpty) count[v] = (count[v] ?? 0) + 1;
  }
  return count.keys.toList()..sort((a, b) {
    final byCount = count[b]!.compareTo(count[a]!);
    return byCount != 0 ? byCount : a.compareTo(b);
  });
}

/// The value shared by every entry, otherwise empty.
String onlyValue(Iterable<String> values) {
  final distinct = values.toSet();
  return distinct.length == 1 ? distinct.first : '';
}

/// The first letter not used yet as a field label, or empty after Z.
String nextPlotLabel(Iterable<Crop> season) {
  final used = {for (final c in season) c.plotLabel};
  for (var i = 0; i < 26; i++) {
    final letter = String.fromCharCode(65 + i);
    if (!used.contains(letter)) return letter;
  }
  return '';
}

/// Area of [parcel] not taken by unfinished crops of [season]; may be zero.
Ares freeArea(Parcel parcel, Iterable<Crop> season) {
  final free =
      parcel.usable - peakUsage(parcel.id, season.where((c) => !c.ended));
  return free > 0 ? free : 0;
}

/// The parcel number inside a TERYT identifier such as
/// `302801_2.0001.123/4`, or null if the text is not a complete one.
String? numberFromCadastralId(String id) =>
    RegExp(r'^\d{6}_\d\.\d{4}\.(?:AR_\d+\.)?(\d+(?:/\d+)?)$')
        .firstMatch(id.trim())?[1];

/// A TERYT identifier of a precinct only, without the parcel number.
bool isPrecinctId(String id) => RegExp(r'^\d{6}_\d\.\d{4}$').hasMatch(id);

/// [id] with [number] added when it names only the precinct.
String completeCadastralId(String id, String number) {
  final precinct = id.trim().replaceFirst(RegExp(r'\.$'), '');
  return isPrecinctId(precinct) && number.trim().isNotEmpty
      ? '$precinct.${number.trim()}'
      : id.trim();
}
