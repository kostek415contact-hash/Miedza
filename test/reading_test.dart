import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/registers/fertiliser_register.dart';
import 'package:miedza/domain/system/accounts.dart';
import 'package:miedza/domain/office/business.dart';
import 'package:miedza/domain/records/live_reading.dart';
import 'package:miedza/domain/records/reading.dart';

const ksef = '''<?xml version="1.0" encoding="UTF-8"?>
<Faktura xmlns="http://crd.gov.pl/wzor/2025/06/25/13775/">
  <Podmiot1><DaneIdentyfikacyjne><Nazwa>Agrosklep</Nazwa></DaneIdentyfikacyjne></Podmiot1>
  <Podmiot2><DaneIdentyfikacyjne><Nazwa>Jan Rolnik</Nazwa></DaneIdentyfikacyjne></Podmiot2>
  <Fa>
    <P_1>2026-03-02</P_1><P_2>FV/12/2026</P_2><P_15>5663.40</P_15>
    <FaWiersz><P_7>Mocznik 46%</P_7><P_8A>t</P_8A><P_8B>2</P_8B><P_11>4000.00</P_11><P_12>8</P_12></FaWiersz>
    <FaWiersz><P_7>Fungicyd</P_7><P_8A>szt.</P_8A><P_8B>3</P_8B><P_11A>1343.40</P_11A></FaWiersz>
  </Fa>
</Faktura>''';

void main() {
  test('a KSeF invoice gives every line with tax', () {
    final r = parseKsef(ksef)!;
    expect(r.date, DateTime(2026, 3, 2));
    expect(r.number, 'FV/12/2026');
    expect(r.party, 'Agrosklep');
    expect(r.total, 5663.40);
    expect(r.lines.map((l) => (l.name, l.quantity, l.unit, l.value)), [
      ('Mocznik 46%', 2, 't', 4320),
      ('Fungicyd', 3, 'pcs', 1343.4),
    ]);
    expect(parseKsef('<Inny/>'), isNull);
    expect(parseKsef('not xml <'), isNull);
  });

  String invoice(String kind, String currency, String rows) =>
      '<Faktura><Fa><KodWaluty>$currency</KodWaluty><P_15>-200</P_15>'
      '<RodzajFaktury>$kind</RodzajFaktury>$rows</Fa></Faktura>';
  String row(num net, {String extra = ''}) =>
      '<FaWiersz><P_7>Lodówka</P_7><P_8A>szt.</P_8A><P_8B>1</P_8B>'
      '<P_11>$net</P_11><P_12>23</P_12>$extra</FaWiersz>';

  test('a correction gives the difference', () {
    final r = parseKsef(
      invoice(
        'KOR',
        'PLN',
        row(1626.01, extra: '<StanPrzed>1</StanPrzed>') + row(1463.41),
      ),
    )!;
    expect(r.lines.map((l) => (l.quantity, l.value)), [(0, -200)]);
  });

  test('a foreign currency is converted only with rates', () {
    final rate = parseKsef(
      invoice('VAT', 'EUR', row(100, extra: '<KursWaluty>4.5</KursWaluty>')),
    )!;
    expect(rate.total, 553.5);
    expect(rate.converted, isTrue);
    final none = parseKsef(invoice('VAT', 'EUR', row(100)))!;
    expect(none.total, isNull);
    expect(none.lines.single.value, 0);
    expect(none.currency, 'EUR');
  });

  test('rows of a printed invoice', () {
    final r = parseText([
      'Data sprzedaży: 01.03.2026',
      'Faktura VAT nr FV 12',
      'Data wystawienia: 02.03.2026',
      'Sprzedawca: PHU Agro Kowalski',
      '1. Saletra amonowa 34 2,5 t 1 900,00 8% 4 750,00 5 130,00',
      '2 Olej napędowy 500 l 6,20 3 100,00',
      'Razem 7 850,00 380,00 8 230,00',
      'Do zapłaty: 8 230,00 zł',
    ]);
    expect(r.date, DateTime(2026, 3, 2));
    expect(r.party, 'PHU Agro Kowalski');
    expect(r.total, 8230);
    expect(r.lines.map((l) => (l.name, l.quantity, l.unit, l.value)), [
      ('Saletra amonowa 34', 2.5, 't', 5130),
      ('Olej napędowy', 500, 'l', 3100),
    ]);
    expect(parseText(['dziękujemy za zakupy']).empty, isTrue);
  });

  test('a till receipt with a long name and a discount', () {
    final r = parseText([
      'AGRO-SKLEP',
      'PARAGON FISKALNY',
      'Sznurek do prasy',
      'rolniczy 2 szt x 30,00 60,00 A',
      'Rabat -5,00',
      'Olej silnikowy 1 szt x 100,00 100,00 A',
      'SUMA PLN 155,00',
    ]);
    expect(r.lines.map((l) => (l.name, l.quantity, l.value)), [
      ('Sznurek do prasy rolniczy', 2, 55),
      ('Olej silnikowy', 1, 100),
    ]);
  });

  test('net prices are brought to the printed total', () {
    final r = parseText([
      'Mocznik 2 t 2000,00 4000,00',
      'Do zapłaty: 4 320,00',
    ]);
    expect(r.lines.single.value, 4320);
  });

  test('frames of the camera make one list', () {
    Reading frame(List<(String, double)> l) => Reading(
      total: 30,
      lines: [
        for (final (n, v) in l) (name: n, unit: 'pcs', quantity: 1, value: v),
      ],
    );
    final live = LiveReading()
      ..add(frame([('Sznurek', 10)]))
      ..add(frame([('Sznurek', 10), ('Siatka', 20)]))
      ..add(frame([('Siatka', 20)]));
    expect(live.lines.map((l) => l.best.name), ['Sznurek', 'Siatka']);
    expect(live.complete, isTrue);
  });

  test('the fertiliser list is found under its title', () {
    final names = fertiliserNames([
      ['Rejestr nawozów'],
      ['Lp.', 'Nazwa nawozu', 'Producent'],
      ['1', 'Agro Super', 'X'],
      ['2', 'Bio Plon', 'Y'],
    ], atLeast: 2);
    expect(names, ['Agro Super', 'Bio Plon']);
    expect(
      () => fertiliserNames([
        ['a', 'b'],
      ]),
      throwsFormatException,
    );
  });

  test('the export keeps spending below zero', () {
    final csv = papersCsv(
      [
        Paper(
          id: '1',
          kind: PaperKind.invoice,
          date: DateTime(2026, 3, 2),
          party: '=cmd',
          lines: const [
            Line(name: 'Mocznik', category: Category.fertiliser, value: 10.5),
          ],
        ),
      ],
      ['a'],
      kind: (k) => k.name,
      category: (c) => c.name,
      unit: (u) => u,
      crops: const {},
      machines: const {},
    );
    expect(csv, contains(";-10,50;"));
    expect(csv, contains(";'=cmd;"));
  });

  test('till receipts without the unit', () {
    final r = parseText([
      'BIEDRONKA',
      'NIP 779-10-11-327',
      'PARAGON FISKALNY',
      'Mleko 3,2% 1l C 2 x3,49 6,98C',
      'FILTR PALIWA 2.000*35,50 71,00A',
      'OLEJ HYDRAULICZNY 20L',
      '1 * 219,00 = 219,00 A',
      'Rękawice 1 8,99 8,99A',
      'SUMA PLN 305,97',
    ]);
    expect(r.party, 'BIEDRONKA');
    expect(
      [for (final l in r.lines) (l.name, l.quantity, l.value)],
      [
        ('Mleko 3,2% 1l', 2.0, 6.98),
        ('FILTR PALIWA', 2.0, 71.0),
        ('OLEJ HYDRAULICZNY 20L', 1.0, 219.0),
        ('Rękawice', 1.0, 8.99),
      ],
    );
  });
}
