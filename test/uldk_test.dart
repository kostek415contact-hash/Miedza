import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/maps/uldk.dart';
import 'package:miedza/domain/records/autofill.dart';

void main() {
  test('reads an answer of the parcel service', () {
    final p = parseUldk(
      '0\n123456_2.0001.236|Obreb|Gmina|236|'
      'SRID=2180;POLYGON((0 0,100 0,100 200,0 200,0 0))\n',
    )!;
    expect(p.id, '123456_2.0001.236');
    expect(p.precinct, 'Obreb');
    expect(p.number, '236');
    expect(p.mapArea, 200); // 2 ha
    expect(parseUldk('-1 brak wyników'), isNull);
  });

  test('holes are subtracted, separate parts added', () {
    expect(
      areaFromWkt(
        'POLYGON((0 0,100 0,100 100,0 100,0 0),(10 10,20 10,20 20,10 20,10 10))',
      ),
      99,
    );
    expect(
      areaFromWkt(
        'MULTIPOLYGON(((0 0,100 0,100 100,0 100,0 0)),'
        '((200 0,300 0,300 100,200 100,200 0)))',
      ),
      200,
    );
  });

  test('a precinct identifier gets the parcel number', () {
    expect(completeCadastralId('123456_2.0001', '236'), '123456_2.0001.236');
    expect(completeCadastralId('123456_2.0001.', '236'), '123456_2.0001.236');
    expect(completeCadastralId('123456_2.0001', ''), '123456_2.0001');
    expect(completeCadastralId('', '236'), '');
  });
}
