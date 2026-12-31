import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/imports/agency_crops.dart';
import 'package:miedza/domain/fields/declared_crops.dart';
import 'package:miedza/domain/fields/geo.dart';
import 'package:miedza/domain/fields/models.dart';

/// A square of [side] metres in EPSG:2180, the last point repeating the first.
List<List<double>> square(double east, double north, double side) => [
  [east, north],
  [east + side, north],
  [east + side, north + side],
  [east, north + side],
  [east, north],
];

String answer(List<(String, String, List<List<double>>)> crops) => jsonEncode({
  'type': 'FeatureCollection',
  'features': [
    for (final (i, (plant, pow, ring)) in crops.indexed)
      {
        'id': 'uprawy.$i',
        'geometry': {
          'type': 'Polygon',
          'coordinates': [ring],
        },
        'properties': {'roslina': plant, 'pow': pow},
      },
  ],
});

void main() {
  final crops = readAgencyCrops(
    answer([
      ('pszenica zwyczajna ozima', '1.00 ha', square(500000, 500000, 100)),
      // the neighbour, sharing the eastern border
      ('rzepak ozimy', '1.00 ha', square(500100, 500000, 100)),
    ]),
  );
  Parcel parcel(int area) => Parcel(
    id: 'p',
    number: '1',
    area: area,
    outline: outlineText(
      readAgencyCrops(answer([('', '', square(500000, 500000, 100))]))
          .single
          .rings,
    ),
  );

  test('takes the crops of the farm and leaves the neighbour', () {
    final own = ownCrops(crops, [parcel(100)]);
    expect(own, hasLength(1));
    expect(own.single.crop.area, 100);
    expect(own.single.parts.single.parcelId, 'p');
    expect(own.single.parts.single.area, 100);
  });

  test('never takes more of a parcel than it has', () {
    expect(ownCrops(crops, [parcel(99)]).single.parts.single.area, 99);
  });

  test('names a plant as the catalog does', () {
    expect(agencyCropName('pszenica zwyczajna ozima'), 'Pszenica ozima');
    String translate(String key) => key == 'crops.maize' ? 'Kukurydza' : key;
    expect(catalogKey('Kukurydza na kiszonkę', translate), 'crops.maize');
  });

  test('asks in degrees and wants metres back', () {
    final q = agencyCropsQuery(parseOutline(parcel(100).outline), 2026);
    expect(q.path, '/geoserver/gsa_public/uprawy_2026/wfs');
    expect(q.queryParameters['srsName'], endsWith('2180'));
    expect(q.queryParameters['bbox'], endsWith('EPSG:4326'));
  });

  test('refuses an answer which is not the data', () {
    expect(() => readAgencyCrops('<html/>'), throwsFormatException);
    expect(() => readAgencyCrops('{}'), throwsFormatException);
  });

  test('finds the downloaded crop which a plot of the application is', () {
    const crop = Crop(
      id: 'c',
      name: 'Pszenica ozima',
      season: 2026,
      parts: [CropPart('p', 100)],
    );
    Crop? find(String name, {int season = 2026}) => unlettered(
      [crop],
      season: season,
      parcelId: 'p',
      area: 101,
      name: name,
      translate: (key) => key,
    );
    expect(find('pszenica ozima')?.id, 'c');
    expect(find('Rzepak ozimy'), isNull);
    expect(find('Pszenica ozima', season: 2025), isNull);
  });

  test('asks at an address typed by hand', () {
    final q = agencyCropsQuery(
      parseOutline(parcel(100).outline),
      2027,
      'https://example.org/{year}/wfs?typeNames=a:b_{year}',
    );
    expect(q.host, 'example.org');
    expect(q.path, '/2027/wfs');
    expect(q.queryParameters['typeNames'], 'a:b_2027');
    expect(usableAgencyAddress(agencyDefaultAddress), isTrue);
    expect(usableAgencyAddress('http://example.org?typeNames=a'), isFalse);
  });

  test('pulls a corner near the border onto it', () {
    final p = parcel(100);
    final corner = parseOutline(p.outline).single.first;
    // about one metre and about ten metres north of the corner
    final near = (lat: corner.lat + 0.000009, lon: corner.lon);
    final far = (lat: corner.lat - 0.00009, lon: corner.lon - 0.00015);
    final moved = onBorders(
      [
        [near, far],
      ],
      [p],
    ).single;
    expect(moved.first.lat, closeTo(corner.lat, 0.000001));
    expect(moved.last, far);
  });

  test('reads the arable area and shares only it among crops', () {
    final found = readEligible(
      '{"features":[{"id":"m.1","geometry":{"type":"Polygon","coordinates":'
      '[[[500000,500000],[500100,500000],[500100,500100],[500000,500000]]]},'
      '"properties":{"id_dz_ref":"000000_0.0001.1","pow":"32857 m2"}}]}',
    );
    expect(found['m.1']!.$1, '000000_0.0001.1');
    expect(found['m.1']!.$2, 32857.0);
    expect(found['m.1']!.$3.single.length, 3);
    const p = Parcel(id: 'p', number: '1', area: 398, arable: 329);
    expect(p.usable, 329);
    expect(Parcel.fromJson('p', p.toJson()).arable, 329);
    expect(const Parcel(id: 'q', number: '2', area: 100).usable, 100);
  });

  test('a crop drawn askew to the border reaches it along the whole side', () {
    GeoPoint at(double x, double y) =>
        (lat: 52 + y / 111320, lon: 19 + x / 68540);
    final parcel = Parcel(
      id: 'p',
      number: '1',
      area: 600,
      outline: outlineText([
        [at(0, 0), at(100, 0), at(100, 600), at(0, 600)],
      ]),
    );
    final drawn = [
      [at(50, -1), at(101.8, 0), at(96.5, 598), at(50, 600)],
    ];
    final moved = onBorders(drawn, [parcel], reach: agencyDrawingReach).single;
    expect(moved[1].lon, closeTo(at(100, 0).lon, 1e-7));
    expect(moved[2].lon, closeTo(at(100, 0).lon, 1e-7));
    expect(moved[2].lat, closeTo(at(0, 600).lat, 1e-7));
    // a strip three metres wide along the border stays a strip
    final strip = [
      [at(96, 100), at(100, 100), at(100, 200), at(96, 200)],
    ];
    final kept = onBorders(strip, [parcel], reach: agencyDrawingReach).single;
    expect(kept.first.lon, closeTo(at(96, 0).lon, 1e-7));
  });
}
