import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/application_pdf.dart';
import 'package:miedza/domain/cut.dart';
import 'package:miedza/domain/geo.dart';
import 'package:miedza/domain/map_trace.dart';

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

  test('two fields are read off a map and laid on their parcel', () {
    const width = 300, height = 300;
    // grey ground; two tinted fields side by side, with dark outlines
    final pixels = Uint8List(width * height * 4);
    void paint(int x, int y, int r, int g, int b) =>
        pixels.setAll((y * width + x) * 4, [b, g, r, 255]);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final within = x >= 80 && x <= 220 && y >= 50 && y <= 250;
        final edge =
            within &&
            (x < 82 || x > 218 || y < 52 || y > 248 || (x >= 160 && x < 162));
        if (edge) {
          paint(x, y, 10, 25, 60);
        } else if (within) {
          paint(x, y, 120, 135, 150);
        } else {
          paint(x, y, 130, 130, 120);
        }
      }
    }
    final sheet = traceSheet(pixels, width, height);
    expect(sheet.fields, hasLength(2));
    // the parcel is 140 m by 200 m, a metre to a pixel
    final areas = {'A': 80 * 200 ~/ 100, 'B': 60 * 200 ~/ 100};
    final fields = matchFields(sheet, areas).first;
    expect(fields['A']!.middle.x, lessThan(fields['B']!.middle.x));
    final flat = Flat((lat: 52.0, lon: 17.0));
    final parcel = [
      for (final (x, y) in [(0, 0), (140, 0), (140, 200), (0, 200), (0, 0)])
        flat.toGeo(x.toDouble(), y.toDouble()),
    ];
    final fit = placeFields(sheet, fields, areas, [parcel])!;
    final there = fit.toPixel(fit.toGeo(fields['A']!.ring.first));
    expect(there.distanceTo(fields['A']!.ring.first), lessThan(0.5));
    final (placed, _) = readSheet(
      pixels,
      width,
      height,
      areas,
      {'A', 'B'},
      [parcel],
    )!;
    final xs = placed['A']!.map((p) => flat.toMetres(p).$1);
    expect(xs.reduce(min), closeTo(0, 4));
    expect(xs.reduce(max), closeTo(80, 4));
    expect(insideOutline(flat.toGeo(110, 100), [placed['B']!]), isTrue);
  });
}
