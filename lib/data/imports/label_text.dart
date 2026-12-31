import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../domain/records/label_limits.dart';
import '../../domain/records/pre_harvest.dart';
import '../../domain/records/register.dart';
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

/// What was found on a label for one crop.
typedef LabelInfo = ({PreHarvest? harvest, LabelLimits limits});

Future<LabelInfo?> _read(RegisterProduct product, String crop) async {
  final dir = await getApplicationSupportDirectory();
  final file = await fetchLabel(product, dir.path, cachedFirst: true);
  if (file == null) return null;
  final text = await _textOf(file);
  return (
    harvest: parsePreHarvest(text, crop),
    limits: parseLabelLimits(text, crop),
  );
}

/// Reads the pre-harvest interval and the limits from the product's label. Null
/// when there is no label. Replaceable in tests.
Future<LabelInfo?> Function(RegisterProduct, String) readLabel = _read;
