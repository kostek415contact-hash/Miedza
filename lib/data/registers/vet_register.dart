import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../domain/animals/vet.dart';
import '../sync/updater.dart';

/// The register of medicinal products of Centrum e-Zdrowia (CC BY 4.0), which
/// includes the veterinary ones with their withdrawal periods.
const _sources = [
  'https://rejestrymedyczne.ezdrowie.gov.pl/api/rpl/medicinal-products/public-pl-report/get-old-csv',
  'https://api.dane.gov.pl/resources/65520,wykaz-produktow-leczniczych-plik-w-formacie-csv/file',
];

const _file = 'vet.json.gz';

/// Off in tests, which have no network.
bool fetchVetRegisterAtOnce = true;

/// Empty until downloaded.
List<VetProduct> vetRegister = const [];
DateTime? vetRegisterDate;

List<VetProduct> _decode(Uint8List gz) => [
  for (final x in jsonDecode(utf8.decode(gzip.decode(gz))) as List)
    VetProduct.fromJson((x as Map).cast()),
];

Uint8List _pack(Uint8List csv) => Uint8List.fromList(
  gzip.encode(
    utf8.encode(
      jsonEncode(vetProducts(utf8.decode(csv, allowMalformed: true))),
    ),
  ),
);

Future<void> loadVetRegister(String dir) async {
  final file = File(p.join(dir, _file));
  if (!file.existsSync()) return;
  try {
    vetRegister = await compute(_decode, await file.readAsBytes());
    vetRegisterDate = file.lastModifiedSync();
  } catch (_) {
    // a damaged file is replaced by the next download
  }
}

Future<void> updateVetRegister(String dir, [OnProgress? onProgress]) async {
  Object? failure;
  for (final source in _sources) {
    try {
      onProgress?.call(const Progress('update.connecting'));
      final csv = await download(Uri.parse(source), onProgress);
      onProgress?.call(const Progress('register.processing'));
      final packed = await compute(_pack, Uint8List.fromList(csv));
      final part = File(p.join(dir, '$_file.part'))
        ..writeAsBytesSync(packed, flush: true);
      part.renameSync(p.join(dir, _file));
      await loadVetRegister(dir);
      return;
    } catch (e) {
      failure = e;
    }
  }
  throw failure!;
}
