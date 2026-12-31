import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../domain/records/register.dart';
import '../registers/register_update.dart';
import '../sync/updater.dart';

const _pairs = [
  'ab',
  'cd',
  'ef',
  'gh',
  'ij',
  'kl',
  'mn',
  'op',
  'qr',
  'st',
  'uv',
  'wx',
  'yz',
];

/// The ministry lists labels on one page per two first letters.
String labelPage(String name) {
  const plain = {
    'ą': 'a',
    'ć': 'c',
    'ę': 'e',
    'ł': 'l',
    'ń': 'n',
    'ó': 'o',
    'ś': 's',
    'ź': 'z',
    'ż': 'z',
  };
  final first = name.trim().toLowerCase().substring(0, 1);
  final letter = plain[first] ?? first;
  final pair = _pairs.firstWhere(
    (x) => x.contains(letter),
    orElse: () => _pairs.first,
  );
  return 'https://www.gov.pl/web/rolnictwo/${pair[0]}-${pair[1]}1';
}

String _plain(String text) =>
    text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9ąćęłńóśźż]'), '');

/// The newest label ("ET dd-mm-yyyy") of [product] on a page, or else the
/// permit that was published with it.
Uri? findLabel(String html, RegisterProduct product) {
  final links = RegExp(
    r'<a\b[^>]*?href="([^"]*/attachment/[^"]+)"[^>]*>(.*?)</a>',
    dotAll: true,
  );
  final name = _plain(product.name);
  final permit = _plain(product.permitNo.split(' ').first);
  String? label, fallback;
  var newest = '';
  for (final a in links.allMatches(html)) {
    final text = _plain(
      a[2]!
          .replaceAll(RegExp(r'<[^>]*>'), ' ')
          .replaceAll('&nbsp;', ' ')
          .replaceAll(invisibleChars, ''),
    );
    if (!text.startsWith(name)) continue;
    final rest = text.substring(name.length);
    final et = RegExp(r'^(?:zast[a-z]*?)?et(\d{2})(\d{2})(\d{4})')
        .firstMatch(rest);
    if (et != null) {
      final date = '${et[3]}${et[2]}${et[1]}';
      if (date.compareTo(newest) > 0) {
        newest = date;
        label = a[1];
      }
    } else if (rest.startsWith(permit) &&
        (rest.contains('zezw') || rest.contains('pozwolenie'))) {
      fallback = a[1];
    }
  }
  final found = label ?? fallback;
  return found == null ? null : Uri.parse(registerPage).resolve(found);
}

/// The label as a PDF file in [dir]. Without a connection the copy downloaded
/// earlier is used. Null when the ministry's page has none.
Future<File?> fetchLabel(
  RegisterProduct product,
  String dir, {
  bool cachedFirst = false,
}) async {
  final safe = product.permitNo.replaceAll(RegExp(r'[^A-Za-z0-9-]'), '_');
  final file = File(p.join(dir, 'labels', '$safe.pdf'));
  if (cachedFirst && file.existsSync()) return file;
  try {
    final html = utf8.decode(
      await download(Uri.parse(labelPage(product.name))),
      allowMalformed: true,
    );
    final url = findLabel(html, product);
    if (url == null) return file.existsSync() ? file : null;
    final bytes = await download(url);
    file.parent.createSync(recursive: true);
    return file..writeAsBytesSync(bytes, flush: true);
  } catch (_) {
    if (file.existsSync()) return file;
    rethrow;
  }
}
