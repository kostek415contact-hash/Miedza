import '../../l10n/strings.dart';

/// Built-in roles have a word in the catalog, the owner's own keep their name.
String roleName(String role) {
  final key = 'role.${role.isEmpty ? 'owner' : role}';
  final text = t(key);
  return text == key ? role : text;
}
