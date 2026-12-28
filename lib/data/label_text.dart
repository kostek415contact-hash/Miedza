import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import '../domain/pre_harvest.dart';
import '../domain/register.dart';
import 'labels.dart';

Future<String> _textOf(File file) async {
  await pdfrxFlutterInitialize();
  final document = await PdfDocument.openFile(file.path);
  try {
    final text = StringBuffer();
    for (final page in document.pages) {
      text.writeln((await page.loadText())?.fullText ?? '');
    }
    return text.toString();
  } finally {
    await document.dispose();
  }
}

Future<PreHarvest?> _read(RegisterProduct product, String crop) async {
  final dir = await getApplicationSupportDirectory();
  final file = await fetchLabel(product, dir.path, cachedFirst: true);
  return file == null ? null : parsePreHarvest(await _textOf(file), crop);
}

/// Reads the pre-harvest interval from the product's label. Null when there is
/// no label or no such section in it. Replaceable in tests.
Future<PreHarvest?> Function(RegisterProduct, String) readPreHarvest = _read;
