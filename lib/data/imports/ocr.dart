import 'dart:io';
import 'dart:math';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../domain/records/rows.dart';

/// Reading a picture works on the phone only; a PDF with text works anywhere.
bool canRead(String extension) =>
    extension == 'pdf' || (Platform.isAndroid && extension.isNotEmpty);

/// The text of a file as rows. Everything happens on the device.
Future<List<String>> readRows(File file) async {
  if (file.path.endsWith('.pdf')) {
    await pdfrxFlutterInitialize();
    final document = await PdfDocument.openFile(file.path);
    try {
      return [
        for (final page in document.pages)
          ...((await page.loadText())?.fullText ?? '').split('\n'),
      ];
    } finally {
      await document.dispose();
    }
  }
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    return textRows(await recognizer.processImage(InputImage.fromFile(file)));
  } finally {
    await recognizer.close();
  }
}

/// The rows of a paper from what was recognised.
List<String> textRows(RecognizedText result) => joinRows([
  for (final block in result.blocks)
    for (final line in block.lines) _piece(line),
]);

Piece _piece(TextLine line) {
  final c = line.cornerPoints;
  if (c.length < 4) {
    final r = line.boundingBox;
    return (
      text: line.text,
      x: r.left,
      y: r.center.dy,
      height: r.height,
      angle: 0,
    );
  }
  // corners: top left, top right, bottom right, bottom left
  return (
    text: line.text,
    x: (c[0].x + c[3].x) / 2,
    y: (c[0].y + c[3].y) / 2,
    height: sqrt(pow(c[3].x - c[0].x, 2) + pow(c[3].y - c[0].y, 2)),
    angle: atan2(c[1].y - c[0].y, c[1].x - c[0].x),
  );
}
