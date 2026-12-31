import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/data/maps/uldk.dart';
import 'package:miedza/domain/office/deadlines.dart';
import 'package:miedza/domain/records/field_work.dart';
import 'package:miedza/domain/fields/geo.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/fields/photo.dart';
import 'package:miedza/domain/office/schemes.dart';
import 'package:miedza/ui/office/deadline_pages.dart';
import 'package:miedza/ui/fields/map_page.dart';
import 'package:miedza/ui/fields/photo_pages.dart';

const outline =
    'SRID=4326;POLYGON((18.10 52.70,18.11 52.70,18.11 52.71,18.10 52.71,'
    '18.10 52.70))';

void main() {
  test('outline, point inside and the map view', () {
    final rings = parseOutline(outline);
    expect(rings.single.first, (lat: 52.70, lon: 18.10));
    expect(insideOutline((lat: 52.705, lon: 18.105), rings), isTrue);
    expect(insideOutline((lat: 52.72, lon: 18.105), rings), isFalse);
    expect(parseUldkOutline('0\n$outline'), outline);
    expect(parseUldkOutline('-1 brak wyników'), isNull);
    final view = MapView(rings.single, 300, 400);
    final (x, y) = view.toCanvas((lat: 52.705, lon: 18.105));
    expect(x, closeTo(150, 0.5));
    expect(y, closeTo(200, 0.5));
    expect(view.ortho(600).queryParameters['HEIGHT'], '800');
    expect('${view.ortho(600)}', contains('&STYLES=&'));
  });

  test('dates follow declarations, manure and certificates', () {
    final found = deadlines(
      today: DateTime(2027, 4, 1),
      parcels: const {'p': '7'},
      declarations: const [
        Declaration(
          season: 2027,
          parcelId: 'p',
          schemes: {EcoScheme.catchCrop, EcoScheme.manure12h},
        ),
      ],
      certificates: [
        Certificate(
          id: 'c',
          kind: CertificateKind.sprayer,
          date: DateTime(2024, 6, 2),
        ),
      ],
      soilTests: const [],
      fertilisations: [
        Fertilisation(
          id: 'f',
          cropId: 'x',
          cropName: 'Żyto',
          parcels: '7',
          date: DateTime(2027, 3, 25),
          type: FertiliserType.naturalSolid,
          name: 'Obornik',
          dose: '20',
          content: '0,5',
          area: 100,
          cropArea: 100,
        ),
      ],
    );
    DateTime on(String key) => found.firstWhere((d) => d.key == key).date;
    expect(applicationEnd(2027), DateTime(2027, 5, 17));
    expect(on('due.manure_photo'), DateTime(2027, 4, 8));
    expect(on('due.sprayer'), DateTime(2027, 6, 2));
    expect(on('due.catch_keep'), DateTime(2028, 2, 15));
  });

  testWidgets('map, photos and dates fit a phone', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 3, 1));
    farm.saveParcel(
      const Parcel(id: 'p', number: '7', area: 500, outline: outline),
    );
    farm.savePhoto(
      FieldPhoto(
        id: 'a',
        date: DateTime(2027, 2, 1),
        parcelId: 'p',
        lat: 52.705,
        lon: 18.105,
      ),
    );
    expect(parcelAt(farm, (lat: 52.701, lon: 18.101)), 'p');
    for (final page in [
      MapPage(farm: farm),
      PhotosPage(farm: farm),
      DeadlinesPage(farm: farm),
      SchemesPage(farm: farm),
      CertificatesPage(farm: farm),
      CertificateForm(farm: farm),
      DeclarationForm(
        farm: farm,
        declaration: const Declaration(
          season: 2027,
          parcelId: 'p',
          schemes: {},
        ),
      ),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(home: page));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$page');
    }
    await tester.tap(
      find.text('Uproszczone systemy uprawy'),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
  });
}
