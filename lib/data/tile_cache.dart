import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import '../domain/tiles.dart';
import 'hedge.dart';
import 'updater.dart';

/// Tiles of the orthophoto kept in memory, for all maps of the app. Only a few
/// are fetched at once, the newest wish first.
class TileCache {
  TileCache({
    Future<List<int>> Function(Uri uri)? fetch,
    this.capacity = 200,
    this.parallel = 6,
    this.uri = tileUri,
  }) : _fetch = fetch ?? download;

  static final shared = TileCache();

  /// The land classes drawn over the photo.
  static final classes = TileCache(
    uri: classUri,
    parallel: 3,
    // the register now and then leaves a question hanging
    fetch: (uri) => hedged(() => download(uri)),
  );

  /// Where a tile is fetched from.
  final Uri Function(Tile tile) uri;

  final Future<List<int>> Function(Uri uri) _fetch;
  final int capacity, parallel;

  final _done = <Tile, Uint8List>{};
  final _waiting = ListQueue<Tile>();
  final _listeners = <Tile, List<void Function(Object? error)>>{};
  var _running = 0;

  Uint8List? operator [](Tile tile) {
    // the last used goes to the end, so that the oldest is dropped first
    final bytes = _done.remove(tile);
    if (bytes != null) _done[tile] = bytes;
    return bytes;
  }

  /// Calls [then] when the tile has arrived or failed.
  void want(Tile tile, void Function(Object? error) then) {
    if (_done.containsKey(tile)) return;
    final known = _listeners[tile];
    if (known != null) {
      if (!known.contains(then)) known.add(then);
      return;
    }
    _listeners[tile] = [then];
    _waiting.addFirst(tile);
    _next();
  }

  /// Forgets wishes not started yet: the map has moved on.
  void drop() {
    for (final tile in _waiting) {
      _listeners.remove(tile);
    }
    _waiting.clear();
  }

  void _next() {
    while (_running < parallel && _waiting.isNotEmpty) {
      final tile = _waiting.removeFirst();
      _running++;
      unawaited(_load(tile));
    }
  }

  Future<void> _load(Tile tile) async {
    Object? failure;
    try {
      final bytes = await _fetch(uri(tile));
      // an error of the server is a page of text
      final picture =
          bytes.length > 2 &&
          (bytes[0] == 255 && bytes[1] == 216 || bytes[0] == 137);
      if (!picture) throw const FormatException('not a picture');
      _done[tile] = Uint8List.fromList(bytes);
      while (_done.length > capacity) {
        _done.remove(_done.keys.first);
      }
    } catch (e) {
      failure = e;
    }
    _running--;
    for (final then in _listeners.remove(tile) ?? const []) {
      then(failure);
    }
    _next();
  }
}
