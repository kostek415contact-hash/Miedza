import 'pl.dart';

/// Looks up a neutral key in the active catalog. `{name}` placeholders are
/// filled from [args].
String t(String key, [Map<String, Object> args = const {}]) {
  var text = polish[key] ?? key;
  for (final e in args.entries) {
    text = text.replaceAll('{${e.key}}', '${e.value}');
  }
  return text;
}
