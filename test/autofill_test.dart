import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/records/autofill.dart';
import 'package:miedza/domain/fields/crop_catalog.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/l10n/pl.dart';

void main() {
  const parcel = Parcel(id: 'p', number: '1', area: 800);
  Crop crop(String label, int area, {DateTime? ended}) => Crop(
    id: label,
    name: 'x',
    season: 2027,
    plotLabel: label,
    parts: [CropPart('p', area)],
    endedOn: ended,
  );

  test('suggestions and defaults', () {
    expect(suggestions(['b', 'a', 'b', '']), ['b', 'a']);
    expect(onlyValue(['Nowa', 'Nowa']), 'Nowa');
    expect(onlyValue(['Nowa', 'Stara']), '');
    expect(nextPlotLabel([crop('A', 100), crop('C', 100)]), 'B');
    expect(freeArea(parcel, [crop('A', 300)]), 500);
    expect(freeArea(parcel, [crop('A', 900)]), 0);
    expect(freeArea(parcel, [crop('A', 300, ended: DateTime(2027, 8))]), 800);
  });

  test('parcel number from a TERYT identifier', () {
    expect(numberFromCadastralId('302801_2.0001.123/4'), '123/4');
    expect(numberFromCadastralId('141201_1.0001.AR_2.57'), '57');
    expect(numberFromCadastralId('302801_2.00'), isNull);
  });

  test('every crop in the catalog has a name', () {
    for (final key in cropCatalog.keys) {
      expect(polish, contains(key));
    }
  });
}
