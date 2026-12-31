/// The assistant: what the model is told and how its answer is read. The model
/// only words answers; dates and limits come from the code.
library;

import 'dart:convert';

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
