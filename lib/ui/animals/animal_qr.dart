import 'dart:io';

import 'package:flutter/services.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../data/core/farm.dart';
import '../../domain/animals/herd.dart';
import '../../l10n/strings.dart';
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

/// Photographs a label and opens the card of its animal. Phones only.
Future<void> scanAnimal(BuildContext context, Farm farm) async {
  final messenger = ScaffoldMessenger.of(context);
  final photo = await ImagePicker().pickImage(source: ImageSource.camera);
  if (photo == null) return;
  final scanner = BarcodeScanner();
  Animal? found;
  try {
    for (final code in await scanner.processImage(
      InputImage.fromFilePath(photo.path),
    )) {
      found ??= animalOfCode(farm, code.rawValue ?? '');
    }
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(t('file.error', {'error': e}))),
    );
    return;
  } finally {
    await scanner.close();
    final file = File(photo.path);
    if (file.existsSync()) file.deleteSync();
  }
  if (!context.mounted) return;
  final animal = found;
  if (animal == null) {
    messenger.showSnackBar(SnackBar(content: Text(t('qr.unknown'))));
    return;
  }
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => AnimalCardPage(farm: farm, id: animal.id),
    ),
  );
}
