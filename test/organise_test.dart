import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/demo.dart';
import 'package:miedza/domain/fields/geo.dart';
import 'package:miedza/domain/records/machine_export.dart';
import 'package:miedza/domain/rotation/organise.dart';
import 'package:miedza/domain/fields/outside.dart';
import 'package:miedza/l10n/strings.dart';
import 'package:miedza/ui/rotation/organise_page.dart';

List<List<GeoPoint>> square(double west) => parseOutline(
  'POLYGON(($west 52,${west + 0.001} 52,${west + 0.001} 52.001,'
  '$west 52.001,$west 52))',
);

void main() {
  test('the queue keeps a crop together and takes the nearest field', () {
    Job job(String parcel, String crop, double lon) =>
        (parcel: parcel, crop: crop, area: 100, at: (lat: 52.0, lon: lon));
    final (order, metres) = workQueue(
      Stage.sow,
      [
        job('a', 'crops.maize', 19.00),
        job('b', 'crops.spring_barley', 19.03),
        job('c', 'crops.maize', 19.02),
      ],
      home: (lat: 52.0, lon: 19.019),
    );
    expect([for (final j in order) j.parcel], ['b', 'c', 'a']);
    expect(metres, greaterThan(2000));
  });

  test('neighbours share a side, not only a corner', () {
    expect(adjoins(square(19), square(19.001)), isTrue);
    expect(adjoins(square(19), square(19.01)), isFalse);
    expect(
      mergeable([
        (parcel: '1', crop: 'x', rings: square(19)),
        (parcel: '2', crop: 'x', rings: square(19.001)),
        (parcel: '3', crop: 'y', rings: square(18.999)),
      ]),
      [('x', '1', '2')],
    );
  });

  test('the plan shows what was added and what was dropped', () {
    final lines = compare(
      [(parcel: 'p', crop: 'a', area: 100)],
      [(parcel: 'p', crop: 'b', area: 100, sown: true, ended: false)],
    );
    expect(lines, hasLength(2));
    expect(lines.firstWhere((l) => l.crop == 'a').grown, 0);
    expect(lines.firstWhere((l) => l.crop == 'b').sown, isTrue);
  });

  test('borders go out as closed rings and a line along the longest side', () {
    final kml = borderKml('1<2', square(19));
    expect(kml, contains('<name>1&lt;2</name>'));
    final points = RegExp(r'<coordinates>(.*)</coordinates>')
        .firstMatch(kml)![1]!
        .split(' ');
    expect(points.first, points.last);
    final (a, b) = longestSide(square(19).first)!;
    expect((a.lat - b.lat).abs(), closeTo(0.001, 1e-9));
  });

  test('the newest clear satellite picture is taken', () {
    String feature(String day, num cloud) =>
        '{"properties":{"datetime":"${day}T10:00:00Z","eo:cloud_cover":$cloud}}';
    final body =
        '{"features":[${feature('2026-12-01', 5)},'
        '${feature('2026-12-20', 90)},${feature('2026-12-10', 15)}]}';
    expect(bestPicture(body)!.day, DateTime(2026, 12, 10));
    expect(bestPicture('{"features":[]}'), isNull);
    final request = ndviRequest(square(19), DateTime(2026, 12, 10));
    final bounds = (request['input'] as Map)['bounds'] as Map;
    expect((bounds['geometry'] as Map)['type'], 'MultiPolygon');
  });

  testWidgets('every organising page builds on a phone', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = demoFarm(clock: () => DateTime(2027, 3, 1));
    await tester.pumpWidget(MaterialApp(home: OrganisePage(farm: farm)));
    for (final key in [
      'organise.queue',
      'organise.stores',
      'organise.application',
      'organise.compare',
      'organise.export',
    ]) {
      await tester.ensureVisible(find.text(t(key)));
      await tester.tap(find.text(t(key)));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull, reason: key);
      if (key == 'organise.compare') {
        await tester.ensureVisible(find.text(t('organise.keep')));
        await tester.tap(find.text(t('organise.keep')));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(t('organise.keep.again')), findsOneWidget);
      }
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
  });
}
