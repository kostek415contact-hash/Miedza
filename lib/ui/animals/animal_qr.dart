
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../data/core/farm.dart';
import '../../domain/animals/herd.dart';
import '../common/live_code_page.dart';
import 'animal_card.dart';
import '../records/records_page.dart';

const _prefix = 'miedza:animal:';

String animalCode(Animal a) => '$_prefix${a.id}';

/// The animal a scanned code stands for.
Animal? animalOfCode(Farm farm, String code) => code.startsWith(_prefix)
    ? farm.animals
          .where((a) => a.id == code.substring(_prefix.length))
          .firstOrNull
    : null;

/// Labels with a code for each animal, to be fixed at the stalls.
Future<Uint8List> qrSheet(List<Animal> animals, ByteData font) {
  final document = pw.Document(
    theme: pw.ThemeData.withFont(base: pw.Font.ttf(font)),
  );
  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      build: (_) => [
        pw.Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final a in animals)
              pw.SizedBox(
                width: 160,
                child: pw.Column(
                  children: [
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(),
                      data: animalCode(a),
                      width: 130,
                      height: 130,
                    ),
                    pw.Text(a.name),
                    pw.Text(a.tag),
                  ],
                ),
              ),
          ],
        ),
      ],
    ),
  );
  return document.save();
}

Future<void> printQrSheet(BuildContext context, Farm farm) async {
  final font = await rootBundle.load('assets/fonts/DejaVuSans.ttf');
  final bytes = await qrSheet([
    for (final a in farm.animals)
      if (a.goneEvent.isEmpty && !a.kind.group) a,
  ], font);
  if (context.mounted) await saveToFile(context, 'miedza-qr.pdf', bytes);
}

/// Reads a label with the camera and opens the card of its animal. Phones only.
Future<void> scanAnimal(BuildContext context, Farm farm) async {
  final value = await scanCode(
    context,
    wanted: (v) => animalOfCode(farm, v) != null,
  );
  if (value == null || !context.mounted) return;
  final animal = animalOfCode(farm, value)!;
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => AnimalCardPage(farm: farm, id: animal.id),
    ),
  );
}
