import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/maps/land_register.dart';
import 'package:miedza/domain/fields/geo.dart';
import 'package:miedza/domain/fields/land_class.dart';

void main() {
  const id = '123456_2.0001.236';

  test('reads the classes from XML and from a table', () {
    const xml =
        '<Layer Name="dzialki"><Feature><Attribute Name="ID_DZIALKI">$id'
        '</Attribute><Attribute Name="KLASOUZYTKI_EGIB">RIIIa, RIVa'
        '</Attribute></Feature></Layer>';
    expect(parseLandClasses(xml, id), 'RIIIa, RIVa');
    const html =
        '<table><tr><th>ID_DZIALKI</th><td>$id</td></tr>'
        '<tr><th>KLASOUZYTKI_EGIB</th>\n<td>RIVb;PsIV</td></tr></table>';
    expect(parseLandClasses(html, id), 'RIVb, PsIV');
  });

  test('reads the table the national service answers with', () {
    const table =
        '<table><tr><td>Identyfikator działki</td><td>$id</td></tr>'
        '<tr><td>Pole pow. w ewidencji gruntów (ha)</td><td>8.49</td></tr>'
        '<tr><td>Oznaczenie użytku</td><td></td></tr>'
        '<tr><td>Oznaczenie konturu</td><td>RIVa,RV,RIVb</td></tr></table>';
    expect(parseLandClasses(table, id), 'RIVa, RV, RIVb');
    expect(parseLandClasses(table, '999999_9.0001.1'), '');
  });

  test('says nothing when the register does not', () {
    expect(parseLandClasses('<Layer Name="dzialki"/>', id), '');
    expect(
      parseLandClasses(
        '<tr><td>KLASOUZYTKI_EGIB</td><td></td></tr>'
        '<tr><td>KW</td><td>abc</td></tr>',
        id,
      ),
      '',
    );
    expect(
      parseLandClasses('<Attribute Name="KLASOUZYTKI_EGIB"/><x>y</x>', id),
      '',
    );
    // another parcel under the point
    expect(
      parseLandClasses(
        '<Attribute Name="ID_DZIALKI">1</Attribute>'
        '<Attribute Name="KLASOUZYTKI_EGIB">RV</Attribute>',
        id,
      ),
      '',
    );
  });

  test('asks about a point inside the border', () {
    // a C shape, whose middle is outside
    final rings = parseOutline(
      'POLYGON((17 52,17.003 52,17.003 52.001,17.001 52.001,'
      '17.001 52.002,17.003 52.002,17.003 52.003,17 52.003,17 52))',
    );
    final point = pointInside(rings)!;
    expect(insideOutline(point, rings), isTrue);
    final box = landRegisterQuery(point).queryParameters['BBOX']!.split(',');
    expect(double.parse(box[0]), closeTo(point.lat - 0.0005, 1e-6));
    expect(double.parse(box[1]), closeTo(point.lon - 0.0005, 1e-6));
  });

  test('classes of merged parcels are named once', () {
    expect(joinSoil(['RIIIa, RIVa', '', 'RIVa; RV']), 'RIIIa, RIVa, RV');
  });
}
