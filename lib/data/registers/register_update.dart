import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../domain/records/register.dart';
import 'register_asset.dart';
import '../sync/updater.dart';
import '../imports/xlsx.dart';

const _site = 'https://www.gov.pl/web/rolnictwo';
const registerPage = '$_site/rejestr-rodkow-ochrony-roslin';
const usesPage = '$_site/wyszukiwarka-srodkow-ochrony-roslin';

final registerName = RegExp(r'rejestr_sor_(\d{4})(\d{2})(\d{2})\.xlsx');
final usesName = RegExp(r'Rejestr_zastosowanie[^<"]*\.xlsx');

/// Zero-width characters, which gov.pl puts into file names to let them wrap.
final invisibleChars = RegExp(
  '[\u00AD\u200B-\u200D\u2060\uFEFF]|&shy;|&ZeroWidthSpace;|'
  '&#(?:173|8203|8204|8205|8288|65279);|'
  '&#[xX](?:AD|200[BbCcDd]|2060|[Ff][Ee][Ff]{2});',
);

/// The address and file name of the link on a gov.pl page naming [name].
({Uri url, String file})? findAttachment(String html, RegExp name) {
  final links = RegExp(
    r'<a\b[^>]*?href="([^"]*/attachment/[^"]+)"[^>]*>.*?</a>',
    dotAll: true,
  );
  for (final a in links.allMatches(html)) {
    final text = a[0]!
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll(invisibleChars, '');
    final file = name.firstMatch(text);
    if (file != null) {
      return (url: Uri.parse(registerPage).resolve(a[1]!), file: file[0]!);
    }
  }
  return null;
}

/// Excel keeps dates as days since 1899-12-30.
String _day(String value) {
  final serial = double.tryParse(value);
  if (serial == null) {
    return value.length < 10 ? value : value.substring(0, 10);
  }
  return DateTime.utc(
    1899,
    12,
    30 + serial.floor(),
  ).toIso8601String().substring(0, 10);
}

/// The compact form of the two spreadsheets, the same as tools/register.py
/// writes. Throws FormatException when they do not look like the register.
Uint8List packRegister(
  ({Uint8List register, Uint8List uses, String date}) input,
) {
  final strings = <String>[], index = <String, int>{};
  int s(String value) => index.putIfAbsent(value, () {
    strings.add(value);
    return strings.length - 1;
  });

  final usage = readXlsx(input.uses);
  final useUntil = {
    for (final u in usage)
      u['NrZezw'] ?? '': _day(u['TerminDoStosowania'] ?? ''),
  };
  final products = <List<Object>>[];
  final number = <String, int>{};
  for (final r in readXlsx(input.register)) {
    final permit =
        r['Nr zezwolenia na dopuszczenie do obrotu środka ochrony roślin'] ??
        '';
    final name = r['Nazwa środka ochrony roślin'] ?? '';
    if (permit.isEmpty || name.isEmpty || number.containsKey(permit)) continue;
    number[permit] = products.length;
    products.add([
      name,
      permit,
      s(r['Rodzaj środka'] ?? ''),
      useUntil[permit] ?? '',
    ]);
  }
  final uses = [
    for (final u in usage)
      if (number[u['NrZezw']] case final product?)
        [
          product,
          s(u['uprawa'] ?? ''),
          s(u['agrofag'] ?? ''),
          s(u['dawka'] ?? ''),
          s(u['termin'] ?? ''),
        ],
  ];
  // a changed layout must not replace a good database with an empty one
  if (products.length < 1000 || uses.length < 5000) {
    throw const FormatException('unexpected register layout');
  }
  return Uint8List.fromList(
    gzip.encode(
      utf8.encode(
        jsonEncode({
          'date': input.date,
          'strings': strings,
          'products': products,
          'uses': uses,
        }),
      ),
    ),
  );
}

/// Downloads the current register from gov.pl, keeps it in [dir] and starts
/// using it.
Future<Register> updateRegister(String dir, [OnProgress? onProgress]) async {
  Future<({Uri url, String file})> find(String page, RegExp name) async {
    final html = utf8.decode(
      await download(Uri.parse(page)),
      allowMalformed: true,
    );
    return findAttachment(html, name) ??
        (throw const FormatException('no file on the page'));
  }

  onProgress?.call(const Progress('update.connecting'));
  final main = await find(registerPage, registerName);
  final usage = await find(usesPage, usesName);
  final first = await download(main.url, onProgress);
  final second = await download(usage.url, onProgress);
  onProgress?.call(const Progress('register.processing'));
  final d = registerName.firstMatch(main.file)!;
  final packed = await compute(packRegister, (
    register: Uint8List.fromList(first),
    uses: Uint8List.fromList(second),
    date: '${d[1]}-${d[2]}-${d[3]}',
  ));
  final part = File(p.join(dir, '$downloadedRegister.part'))
    ..writeAsBytesSync(packed, flush: true);
  part.renameSync(p.join(dir, downloadedRegister));
  return register = await compute(decodeRegister, packed);
}
