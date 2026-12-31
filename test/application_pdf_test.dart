import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/office/application_pdf.dart';

void main() {
  test('the table and the maps of an application', () {
    final a = readApplicationPdf([
      'WNIOSEK O PRZYZNANIE PŁATNOŚCI NA ROK 2026',
      'XI. OŚWIADCZENIE\r\nA kukurydza na\r\nziarno 3 28 123456_2.0001\r\n.15/2 '
          '3 28 ONW, PWD, E_WSG\r\nB pszenica zwyczajna ozima 0 04 '
          '123456_2.0001.16 0 04 UPP',
      'Numer producenta 000000000 A | B, C Nr mapy 1/2\r\nGU: ONW DzRef: 15/2',
      'Numer producenta 000000000 A Nr mapy 2/2\r\nEKO: E_WSG DzRef: 15/2',
    ]);
    expect(a.season, 2026);
    expect(a.rows.map((r) => '${r.label} ${r.area} ${r.number}'), [
      'A 328 15/2',
      'B 4 16',
    ]);
    expect(a.rows.first.parcelId, '123456_2.0001.15/2');
    expect(a.rows.first.codes, ['ONW', 'PWD', 'E_WSG']);
    expect(cropName(a.rows.last.crop), 'Pszenica ozima');
    expect(a.sheets.single.page, 2);
    expect(() => readApplicationPdf(['a letter']), throwsFormatException);
  });
}
