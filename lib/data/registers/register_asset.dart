import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../domain/records/register.dart';

/// The register built into the app; empty until [loadRegister] finishes.
Register register = Register.empty;

Register decodeRegister(Uint8List gz) => Register.fromJson(
  (jsonDecode(utf8.decode(gzip.decode(gz))) as Map).cast<String, Object?>(),
);

/// Name of the register the user has downloaded.
const downloadedRegister = 'register.json.gz';

/// Loads the built-in register, or the one in [dir] when that is newer.
Future<void> loadRegister(String dir) async {
  final data = await rootBundle.load('assets/register.json.gz');
  register = await compute(decodeRegister, data.buffer.asUint8List());
  final file = File(p.join(dir, downloadedRegister));
  if (!file.existsSync()) return;
  try {
    final own = await compute(decodeRegister, await file.readAsBytes());
    if (!own.date!.isBefore(register.date!)) register = own;
  } catch (_) {
    // a damaged file: the built-in register stays
  }
}
