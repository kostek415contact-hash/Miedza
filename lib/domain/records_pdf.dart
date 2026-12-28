import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// One table of the document.
typedef PdfSection = ({
  String title,
  List<String> header,
  List<List<String>> rows,
});

/// Records of a period as a landscape A4 document. [fonts] must hold Polish
/// letters. Empty sections are left out.
Future<Uint8List> recordsPdf({
  required String title,
  required List<PdfSection> sections,
  required String Function(int page, int pages) footer,
  required ByteData font,
  required ByteData boldFont,
}) {
  final document = pw.Document(
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(font),
      bold: pw.Font.ttf(boldFont),
    ),
  );
  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(24),
      maxPages: 500,
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          footer(context.pageNumber, context.pagesCount),
          style: const pw.TextStyle(fontSize: 8),
        ),
      ),
      build: (context) => [
        pw.Text(title, style: const pw.TextStyle(fontSize: 14)),
        for (final s in sections)
          if (s.rows.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(s.title, style: const pw.TextStyle(fontSize: 11)),
            pw.SizedBox(height: 4),
            pw.TableHelper.fromTextArray(
              headers: s.header,
              data: s.rows,
              cellStyle: const pw.TextStyle(fontSize: 7),
              headerStyle: pw.TextStyle(
                fontSize: 7,
                fontWeight: pw.FontWeight.bold,
              ),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
              ),
              cellPadding: const pw.EdgeInsets.all(3),
              cellAlignment: pw.Alignment.topLeft,
            ),
          ],
      ],
    ),
  );
  return document.save();
}
