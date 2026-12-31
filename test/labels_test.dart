import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/imports/labels.dart';
import 'package:miedza/domain/records/register.dart';

void main() {
  const product = RegisterProduct('Kaliber 240 EW', 'R-5/2020 h.r.', 'x', null);
  String link(String id, String text) =>
      '<a href="/attachment/$id" download>$text<br><span>0.5MB</span></a>';

  test('the newest label of the product is chosen', () {
    final html = [
      link('dec', 'Kaliber 240 EW - R-5/2020d (dec, publ)'),
      link('old', 'Kaliber 240 EW - ET 07-12-2024'),
      link('new', 'Kaliber 240 EW - ET 05-08-2025'),
      link('other', 'Kaliber 240 EW Plus - ET 01-01-2026'),
    ].join();
    expect(findLabel(html, product)!.path, '/attachment/new');
  });

  test('without a label the published permit is used', () {
    final html = link('z', 'Kaliber 240 EW - R-5/2020 (zezw, publ)');
    expect(findLabel(html, product)!.path, '/attachment/z');
    expect(findLabel('', product), isNull);
  });

  test('pages are chosen by the first letter', () {
    expect(labelPage('Kaliber'), endsWith('/k-l1'));
    expect(labelPage('Żbik'), endsWith('/y-z1'));
    expect(labelPage('1,4Sight'), endsWith('/a-b1'));
  });
}
