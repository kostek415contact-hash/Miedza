import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/imports/xlsx.dart';
import 'package:miedza/domain/records/rows.dart';

void main() {
  test('the first sheet is read by the titles of its columns', () {
    final zip = Archive();
    void add(String name, String xml) {
      final bytes = utf8.encode(xml);
      zip.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    add(
      'xl/sharedStrings.xml',
      '<sst><si><t>Nazwa</t></si><si><r><t>Mocz</t></r><r><t>nik</t></r></si></sst>',
    );
    add(
      'xl/worksheets/sheet1.xml',
      '<worksheet><sheetData>'
          '<row><c r="A1" t="s"><v>0</v></c><c r="C1" t="inlineStr"><is><t>N</t></is></c></row>'
          '<row><c r="A2" t="s"><v>1</v></c><c r="C2"><v>46</v></c></row>'
          '</sheetData></worksheet>',
    );
    final bytes = Uint8List.fromList(ZipEncoder().encode(zip));
    expect(readXlsx(bytes), [
      {'Nazwa': 'Mocznik', 'N': '46'},
    ]);
    expect(readXlsxRows(bytes).first, ['Nazwa', '', 'N']);
  });

  test('pieces of a turned paper go back into rows', () {
    Piece piece(String text, double x, double y) =>
        (text: text, x: x, y: y, height: 10, angle: 0);
    expect(
      joinRows([
        piece('5', 100, 31),
        piece('Saletra', 0, 30),
        piece('Faktura', 0, 0),
      ]),
      ['Faktura', 'Saletra 5'],
    );
  });
}
