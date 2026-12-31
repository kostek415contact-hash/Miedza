import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'server_api.dart';

/// A lasting connection (PocketBase realtime): the server tells that something
/// has changed. The data itself comes with the usual exchange.
class LiveUpdates {
  LiveUpdates(this.server, this.token, this.onChange);

  final String server;

  /// The token changes with every refresh of the login.
  final String Function() token;
  final void Function() onChange;

  HttpClient? _client;
  bool _stopped = false;
  Timer? _retry;
  var _wait = 2;

  Future<void> start() async {
    final client = _client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(Uri.parse('$server/api/realtime'));
      request.followRedirects = false;
      request.headers.set('accept', 'text/event-stream');
      final response = await request.close();
      if (response.statusCode != 200) throw const HttpException('realtime');
      var event = '';
      final lines = response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          // the server ends a quiet connection after 5 minutes: a longer
          // silence means that it died on the way
          .timeout(const Duration(minutes: 6));
      await for (final line in lines) {
        if (_stopped) return;
        if (line.startsWith('event:')) {
          event = line.substring(6).trim();
        } else if (line.startsWith('data:')) {
          if (event == 'PB_CONNECT') {
            final data = jsonDecode(line.substring(5)) as Map;
            await callServer(
              server,
              'POST',
              '/api/realtime',
              token: token(),
              body: {
                'clientId': data['clientId'],
                'subscriptions': ['changes/*'],
              },
            );
            _wait = 2;
            // something may have changed before the connection
            onChange();
          } else if (event == 'changes/*') {
            onChange();
          }
        }
      }
    } catch (_) {
      // no network or no server: try again later
    } finally {
      client.close(force: true);
    }
    if (_stopped || _client != client) return;
    _retry = Timer(Duration(seconds: _wait), start);
    if (_wait < 60) _wait *= 2;
  }

  void stop() {
    _stopped = true;
    _retry?.cancel();
    _client?.close(force: true);
  }
}
