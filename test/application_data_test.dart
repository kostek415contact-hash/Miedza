import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/office/application_pdf.dart';

// made-up data laid out as the system prints an application
const pages = [
  'WNIOSEK O PRZYZNANIE PŁATNOŚCI NA ROK 2026\n'
      'X Dobrostan krów mlecznych\n'
      'Dobrostan owiec\n'
      'X Wsparcia dochodów związanego z produkcją do krów\n'
      '111222333-PLA-26-0002 Status wniosku: Przyjęty 1/6',
  'X. OŚWIADCZENIE O DZIAŁKACH REFERENCYJNYCH\n'
      '1 kujawsko-pomorskie warszawski zachodni Nowa Wieś STARE '
      'PRZYKŁADOWO 0003 12/4 5.20\n'
      '2 mazowieckie płocki Bielsk PRZYKŁADOWO 0003 7 1.05\n'
      '111222333-PLA-26-0002 Status wniosku: Przyjęty 2/6',
  'XI. OŚWIADCZENIE\n'
      'A owies 2 10 123456_2.0003 .12/4 2 10 ONW, PWD, E_MPW\n'
      'B żyto ozime 3 00 123456_2.0003 .12/4 3 00 ONW, PWD, UPP\n'
      'C łubin 1 05 123456_2.0003 .7 1 05 ONW, PWD, E_MPW\n',
  'Dane szczegółowe upraw w zakresie praktyk\nE_MPW – wsiewki E_MPW – \n'
      'międzyplony\nA owies facelia, \ngorczyca\nB żyto ozime\n'
      'C łubin rzodkiew\n111222333-PLA-26-0002 Status wniosku: Przyjęty',
  'Sumaryczne powierzchnie deklarowane do płatności bezpośrednich\n'
      'Nazwa płatności Powierzchnia\n'
      'Podstawowe wsparcie dochodów 6.15\n'
      'Sumaryczne powierzchnie deklarowane do ekoschematów\n'
      'Międzyplon ozimy/Wsiewki śródplonowe Międzyplon ozimy 3.15\n'
      'Sumaryczne powierzchnie niezgłoszone\n'
      'Coś niezgłoszonego 1.00\n'
      '111222333-PLA-26-0002 Status wniosku: Przyjęty',
];

void main() {
  final read = readApplicationPdf(pages);

  test('where the parcels lie and how much is farmed', () {
    final land = read.land['12/4']!;
    expect(land.area, 520);
    expect(land.province, 'kujawsko-pomorskie');
    expect(land.county, 'warszawski zachodni');
    expect(land.commune, 'Nowa Wieś');
    expect(land.precinct, 'STARE PRZYKŁADOWO');
    expect(read.land['7']!.area, 105);
    expect(read.land['7']!.commune, 'Bielsk');
  });

  test('the plants of the catch crops', () {
    expect(read.catchCrops, {'A': 'facelia, gorczyca', 'C': 'rzodkiew'});
  });

  test('numbers, state and payments', () {
    final info = read.info;
    expect(info.document, '111222333-PLA-26-0002');
    expect(info.producer, '111222333');
    expect(info.status, 'Przyjęty');
    expect(info.payments, [
      (name: 'Podstawowe wsparcie dochodów', ares: 615),
      (name: 'Międzyplon ozimy/Wsiewki śródplonowe', ares: 315),
    ]);
    expect(info.welfare, [
      'Dobrostan krów mlecznych',
      'Wsparcia dochodów związanego z produkcją do krów',
    ]);
  });
}
