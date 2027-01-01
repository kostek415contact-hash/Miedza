/// The assistant: what the model is told and how its answer is read. The model
/// only words answers; dates and limits come from the code.
library;

import 'dart:convert';

import 'command.dart';

/// The instruction before every question. [facts] is all the model may know
/// about the farm.
String assistantPrompt(String facts) =>
    'Jesteś asystentem w aplikacji dla rolnika. Odpowiadaj po polsku, krótko '
    'i prostymi słowami. O gospodarstwie mów tylko to, co jest w DANYCH; jeśli '
    'czegoś tam nie ma, powiedz, że tego nie ma w aplikacji. Nie wymyślaj '
    'środków, dawek, karencji, terminów ani przepisów: odeślij do etykiety, '
    'lekarza weterynarii, doradcy albo ekranu „Normy i przepisy”. Niczego sam '
    'nie zapisujesz.\n\nDANE:\n$facts';

/// The next words in one line of a streamed answer, null when it has none.
String? streamedText(String line) {
  if (!line.startsWith('data:')) return null;
  final data = line.substring(5).trim();
  if (data.isEmpty || data == '[DONE]') return null;
  try {
    final choices = (jsonDecode(data) as Map)['choices'] as List;
    if (choices.isEmpty) return null;
    final text = ((choices.first as Map)['delta'] as Map?)?['content'];
    return text is String && text.isNotEmpty ? text : null;
  } on Object {
    return null;
  }
}

/// [lines] cut so that the facts and the question fit the memory of a small
/// model.
String trimFacts(Iterable<String> lines, {int limit = 5000}) {
  final out = StringBuffer();
  for (final line in lines) {
    if (out.length + line.length + 1 > limit) break;
    out.writeln(line);
  }
  return out.toString();
}

/// The kinds of field entries a sentence can hold.
const saidKinds = [
  'spray',
  'fertilisation',
  'ploughing',
  'cultivation',
  'harrowing',
  'rolling',
  'sowing',
  'mowing',
  'harvest',
];

const entriesSchema = <String, Object>{
  'type': 'object',
  'properties': {
    'entries': {
      'type': 'array',
      'maxItems': 4,
      'items': {
        'type': 'object',
        'properties': {
          'kind': {'type': 'string', 'enum': saidKinds},
          'text': {'type': 'string'},
          'crop': {'type': 'string'},
          'parcel': {'type': 'string'},
          'product': {'type': 'string'},
        },
        'required': ['kind', 'text', 'crop', 'parcel', 'product'],
      },
    },
  },
  'required': ['entries'],
};

/// Asks the model only to cut and label the sentence: dates and doses are read
/// from the words by the code.
String entriesPrompt(Iterable<String> crops) =>
    'Rolnik opisuje, co zrobił w polu. Wypisz osobno każdą pracę jako JSON. '
    'kind: spray (oprysk), fertilisation (nawożenie), ploughing (orka), '
    'cultivation (uprawki), harrowing (bronowanie), rolling (wałowanie), '
    'sowing (siew), mowing (koszenie), harvest (zbiór). '
    'Wypisz tylko prace nazwane w zdaniu. Nie dodawaj prac, które zwykle im '
    'towarzyszą, na przykład bronowania po orce. '
    'text: dokładnie ten fragment zdania, słowo w słowo. crop: roślina, '
    'parcel: numer działki, product: nazwa środka lub nawozu. Gdy czegoś nie '
    'powiedziano, wpisz pusty napis. Uprawy w gospodarstwie: '
    '${crops.join(', ')}.';

/// One work the model found in a sentence, holding only what was really said.
typedef Said = ({
  String kind,
  String text,
  String crop,
  String parcel,
  String product,
});

List<String> _words(String s) => [
  for (final w in s.toLowerCase().split(RegExp(r'[\s,.;:!?()"„”]+')))
    if (w.isNotEmpty) w,
];

/// The entries in the answer of the model, checked against [sentence]: a word
/// the farmer did not say is not taken over.
List<Said> readEntries(String answer, String sentence) {
  final List<Object?> list;
  try {
    final from = answer.indexOf('{');
    final to = answer.lastIndexOf('}');
    final json = jsonDecode(answer.substring(from, to + 1)) as Map;
    list = json['entries'] as List;
  } on Object {
    return const [];
  }
  final said = _words(sentence).toSet();
  bool heard(String name) => mentioned(sentence, [name], (n) => n).isNotEmpty;
  final out = <Said>[];
  for (final e in list.take(4)) {
    if (e is! Map) continue;
    final kind = e['kind'];
    if (kind is! String || !saidKinds.contains(kind)) continue;
    String of(String key) => e[key] is String ? (e[key] as String).trim() : '';
    final text = of('text');
    final own = text.isNotEmpty && _words(text).every(said.contains);
    final crop = of('crop');
    final parcel = of('parcel');
    final product = of('product');
    out.add((
      kind: kind,
      // a fragment which is not the farmer's words counts only when it is alone
      text: own ? text : (list.length == 1 ? sentence : ''),
      crop: crop.isNotEmpty && heard(crop) ? crop : '',
      parcel: said.contains(parcel.toLowerCase()) ? parcel : '',
      product: product.isNotEmpty && heard(product) ? product : '',
    ));
  }
  return out;
}

/// The entries the farmer really named. [named] tells whether the words of a
/// kind of work are in a sentence. An entry the words do not show is kept only
/// when it stands on its own fragment: a model likes to add the works which
/// usually go with the one said. When nothing is recognised, all are left for
/// the farmer to judge.
List<Said> onlyNamed(
  List<Said> said,
  bool Function(String kind, String sentence) named,
  String sentence,
) {
  final sure = [
    for (final s in said)
      if (named(s.kind, sentence)) s,
  ];
  if (sure.isEmpty) return said;
  final taken = {for (final s in sure) ..._words(s.text)};
  return [
    for (final s in said)
      if (sure.contains(s) ||
          s.text.isNotEmpty && !_words(s.text).any(taken.contains))
        s,
  ];
}

const picturePrompt =
    'Jesteś pomocą dla rolnika oglądającego roślinę na zdjęciu. Odpowiadaj po '
    'polsku, krótko. Napisz: co widać, najwyżej trzy możliwe przyczyny '
    '(choroba, szkodnik, chwast albo niedobór) i po czym je odróżnić w polu. '
    'Bądź konkretny: podaj nazwy chorób, szkodników i chwastów, opisz kolor, '
    'kształt i miejsce zmian, które widzisz. Nie pisz ogólnych rad o '
    'pielęgnacji. '
    'Jeśli zdjęcie nie wystarcza, powiedz, że nie wiadomo. Nie polecaj '
    'środków ani dawek.';
