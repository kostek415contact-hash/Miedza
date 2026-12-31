import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/office/application_gml.dart';
import 'package:miedza/domain/office/schemes.dart';
import 'package:miedza/ui/office/application_import.dart';

// made up, after the published description of the export
String _gml(String srs, String pos) =>
    '''
<wfs:FeatureCollection xmlns:wfs="http://www.opengis.net/wfs/2.0" xmlns:gml="http://www.opengis.net/gml/3.2" xmlns:u="https://www.arimr.gov.pl/gospodarstwa/uprawa">
 <wfs:member><u:uprawa>
  <u:geometry><gml:Polygon srsName="$srs"><gml:exterior><gml:LinearRing>
   <gml:posList>$pos</gml:posList>
  </gml:LinearRing></gml:exterior></gml:Polygon></u:geometry>
  <u:oznaczenie_uprawy>A</u:oznaczenie_uprawy>
  <u:powierzchnia>1.00</u:powierzchnia>
  <u:lista_platnosci>PWD,UPP</u:lista_platnosci>
  <u:lista_ekoschematow>KOD1</u:lista_ekoschematow>
 </u:uprawa></wfs:member>
</wfs:FeatureCollection>''';

const _east =
    '400000 500000 400100 500000 400100 500100 400000 500100 400000 500000';
const _north =
    '500000 400000 500000 400100 500100 400100 500100 400000 500000 400000';

void main() {
  test('PL-1992 lands where it should', () {
    final p = fromPuwg92(500000, 500000);
    expect(p.lon, closeTo(19, 1e-9));
    expect(p.lat, closeTo(52.35, 0.1));
  });

  test('both axis orders give the same parcel', () {
    final a = readApplicationGml(_gml('EPSG:2180', _east)).single;
    final b = readApplicationGml(_gml('urn:ogc:def:crs:EPSG::2180', _north))
        .single;
    expect((a.label, a.area), ('A', 100));
    expect(a.payments, ['PWD', 'UPP']);
    expect(a.ecoSchemes, ['KOD1']);
    expect(a.outline, b.outline);
    expect(a.outline, startsWith('MULTIPOLYGON((('));
    expect(() => readApplicationGml('<a/>'), throwsFormatException);
    expect(() => readApplicationGml('%PDF'), throwsFormatException);
  });

  test('the border of one parcel in PL-2000', () {
    const xml =
        '<a xmlns:gml="http://www.opengis.net/gml">'
        '<gml:Polygon srsName="EPSG:2177"><gml:exterior><gml:LinearRing>'
        '<gml:posList>5863000 6446000 5863000 6446100 5863100 6446100 '
        '5863100 6446000 5863000 6446000</gml:posList>'
        '</gml:LinearRing></gml:exterior></gml:Polygon></a>';
    final b = readParcelGml(xml, '123456_2.0001.213_1.gml');
    expect((b.number, b.cadastralId), ('213/1', '123456_2.0001.213/1'));
    expect(b.area, 100);
    final p = fromPuwg2000(6500000, 5863000, 6);
    expect(p.lon, closeTo(18, 1e-9));
    expect(p.lat, closeTo(52.9, 0.1));
    expect(() => readParcelGml('<a/>', 'x.gml'), throwsFormatException);
  });

  testWidgets('import adds a parcel and a crop once', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory(), clock: () => DateTime(2026, 12, 29));
    final declared = readApplicationGml(_gml('EPSG:2180', _east));
    for (var i = 0; i < 2; i++) {
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: ApplicationImportPage(farm: farm, declared: declared),
        ),
      );
      await tester.enterText(find.byType(TextFormField).last, 'Gryka');
      await tester.tap(find.text('Zapisz'));
      await tester.pumpAndSettle();
    }
    expect(farm.parcels.single.number, 'A');
    expect(farm.crops.single.name, 'Gryka');
    expect(farm.crops.single.shape, declared.single.outline);
    expect(
      farm.declarations.where((d) => d.schemes.isNotEmpty),
      <Declaration>[],
    );
    expect(tester.takeException(), isNull);
  });
}
