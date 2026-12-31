import 'animals.dart';
import '../records/export.dart';
import 'herd.dart';

typedef Label = String Function(String key);

String _day(DateTime? d) => d?.toIso8601String().substring(0, 10) ?? '';

/// Separated by semicolons, with a byte order mark for spreadsheets.
String _csv(List<List<String>> lines) =>
    '\uFEFF${lines.map((l) => '${l.map(csvCell).join(';')}\r\n').join()}';

String _sex(bool? female, Label t) =>
    female == null ? '' : t(female ? 'animal.female' : 'animal.male');

/// The register of events, oldest first.
String animalEventsCsv(
  Iterable<AnimalEvent> events,
  List<String> header,
  Label t,
) => _csv([
  header,
  for (final e in inOrder(events))
    [
      _day(e.date),
      t('animal.${e.species.name}'),
      t('animal.kind.${e.kind.name}'),
      e.tag,
      '${e.count}',
      _sex(e.female, t),
      e.mother,
      e.note,
      _day(e.reported),
    ],
]);

/// The animals on the farm now.
String animalsCsv(
  Iterable<Animal> animals,
  Iterable<Building> buildings,
  List<String> header,
  Label t, {
  Map<String, String> owners = const {},
}) {
  final names = {for (final b in buildings) b.id: b.name};
  return _csv([
    [...header, if (owners.isNotEmpty) t('owner.column')],
    for (final a in animals)
      if (a.goneEvent.isEmpty)
        [
          a.tag,
          a.name,
          t('animal.${a.kind.species.name}'),
          t('herd.kind.${a.kind.name}'),
          _sex(a.female, t),
          _day(a.born),
          names[a.building] ?? '',
          '${a.count}',
          t('herd.tag.${a.tagState.name}'),
          if (owners.isNotEmpty) owners[a.owner] ?? '',
        ],
  ]);
}
