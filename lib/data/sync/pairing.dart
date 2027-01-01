/// What the code shown by one device tells another: where the server is, which
/// account to use and a one-time [secret] with which the other device asks to
/// be let in. Never the password or a token.
String pairingText(String server, String email, [String secret = '']) => Uri(
  scheme: 'miedza',
  host: 'pair',
  queryParameters: {
    'server': server,
    'email': email,
    if (secret.isNotEmpty) 'secret': secret,
  },
).toString();

({String server, String email, String secret})? readPairing(String text) {
  final uri = Uri.tryParse(text.trim());
  if (uri == null || uri.scheme != 'miedza' || uri.host != 'pair') return null;
  final server = uri.queryParameters['server'] ?? '';
  final address = Uri.tryParse(server);
  if (address == null ||
      !['http', 'https'].contains(address.scheme) ||
      address.host.isEmpty) {
    return null;
  }
  return (
    server: server,
    email: uri.queryParameters['email'] ?? '',
    secret: uri.queryParameters['secret'] ?? '',
  );
}
