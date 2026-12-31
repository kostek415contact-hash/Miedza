import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/maps/tile_cache.dart';
import 'package:miedza/domain/fields/geo.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/fields/tiles.dart';

void main() {
  test('areas are said in square metres, ares or hectares', () {
    expect(formatArea(40), '40 m²');
    expect(formatArea(250), '2,5 a (0,03 ha)');
    expect(formatArea(3500), '35 a (0,35 ha)');
    expect(formatArea(12340), '1,23 ha');
  });

  test('tiles cover the view and keep their names when it moves', () {
    final view = MapView([(lat: 52.8, lon: 17.2)], 400, 300);
    final level = tileLevel(view);
    final tiles = tilesAt(view, level);
    expect(tiles.length, inInclusiveRange(1, 9));
    final first = tileBounds(tiles.first), last = tileBounds(tiles.last);
    expect(first.south, lessThanOrEqualTo(view.south));
    expect(first.west, lessThanOrEqualTo(view.west));
    expect(last.north, greaterThanOrEqualTo(view.north));
    expect(last.east, greaterThanOrEqualTo(view.east));
    final moved = view.zoomed(1, (
      lat: view.centre.lat,
      lon: view.centre.lon + (view.east - view.west) / 10,
    ));
    expect(
      tilesAt(moved, level).toSet().intersection(tiles.toSet()),
      isNotEmpty,
    );
    expect(tileUri(tiles.first).query, contains('STYLES=&'));
  });

  test('a tile is fetched once; a failed one may be asked again', () async {
    var calls = 0;
    var broken = true;
    final cache = TileCache(
      fetch: (uri) async {
        calls++;
        return broken ? '<xml>'.codeUnits : [255, 216, 255, 0];
      },
    );
    const tile = (z: 15, x: 1, y: 2);
    Object? failure;
    void then(Object? error) => failure = error;
    cache.want(tile, then);
    cache.want(tile, then);
    await pumpEventQueue();
    expect((calls, failure != null, cache[tile]), (1, true, null));
    broken = false;
    cache.want(tile, then);
    await pumpEventQueue();
    cache.want(tile, then);
    expect((calls, failure, cache[tile] != null), (2, null, true));
  });
}
