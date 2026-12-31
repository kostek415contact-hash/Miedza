/// What the code shown by one device tells another: where the server is and
/// which account to use. Never the password.
String pairingText(String server, String email) => Uri(
  scheme: 'miedza',
  host: 'pair',
  queryParameters: {'server': server, 'email': email},
).toString();

({String server, String email})? readPairing(String text) {
  final uri = Uri.tryParse(text.trim());
  if (uri == null || uri.scheme != 'miedza' || uri.host != 'pair') return null;
  final server = uri.queryParameters['server'] ?? '';
  final address = Uri.tryParse(server);
  if (address == null ||
      !['http', 'https'].contains(address.scheme) ||
      address.host.isEmpty) {
    return null;
  }
  return (server: server, email: uri.queryParameters['email'] ?? '');
}
