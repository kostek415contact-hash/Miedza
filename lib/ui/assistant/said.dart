/// From what the model read in a sentence to entries ready to be checked.
library;

import '../../data/core/farm.dart';
import '../../data/registers/register_asset.dart';
import '../../domain/assistant/assistant.dart';
import '../../domain/assistant/command.dart';
import '../../domain/records/field_work.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';

/// The words which name a day, by the number of days from today.
Map<int, List<String>> dayWords() => {
  for (final (days, key) in [
    (-2, 'before'),
    (-1, 'yesterday'),
    (0, 'today'),
    (1, 'tomorrow'),
  ])
    days: t('say.day.$key').split(','),
};

/// An entry to be checked and saved by the user.
typedef Prepared = ({
  Object choice,
  String sentence,
  String? cropId,
  DateTime? date,
  String? amount,
  String? product,
});

/// The crops of this season a work can be entered for.
List<Crop> growing(Farm farm) => [
  for (final c in farm.crops)
    if (c.season == farm.season && !c.ended) c,
];

List<Prepared> prepare(Farm farm, List<Said> said, String sentence) {
  final numbers = {for (final p in farm.allParcels) p.id: p.number};
  final units = t('say.units').split(',');
  return [
    for (final s in onlyNamed(
      said,
      (kind, text) =>
          entryOf(text, {kind: t('say.words.$kind').split(',')}) != null,
      sentence,
    ))
      () {
        var crops = growing(farm);
        if (s.crop.isNotEmpty) {
          crops = mentioned(s.crop, crops, (c) => c.name);
        }
        if (s.parcel.isNotEmpty) {
          crops = [
            for (final c in crops)
              if (c.parts.any((p) => numbers[p.parcelId] == s.parcel)) c,
          ];
        }
        final said = s.crop.isNotEmpty || s.parcel.isNotEmpty;
        String? product;
        if (s.product.isNotEmpty && s.kind == 'spray') {
          final names = {
            ...farm.treatments.expand((x) => x.products).map((p) => p.name),
            ...register.products.map((p) => p.name),
          };
          final found = mentioned(s.product, names, (n) => n);
          if (found.length == 1) product = found.single;
        }
        return (
          choice: switch (s.kind) {
            'spray' || 'fertilisation' => s.kind as Object,
            _ => WorkKind.values.byName(s.kind),
          },
          sentence: s.text.isEmpty ? sentence : s.text,
          cropId: said && crops.length == 1 ? crops.single.id : null,
          date:
              dayOf(s.text, farm.today, dayWords()) ??
              dayOf(sentence, farm.today, dayWords()),
          // a dose belongs to the fragment it was said in
          amount: s.text.isEmpty ? '' : amountOf(s.text, units),
          product: product,
        );
      }(),
  ];
}
