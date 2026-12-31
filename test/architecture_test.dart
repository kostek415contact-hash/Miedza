import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The layers: domain knows neither the screen nor the disk, data knows no
/// screen. Texts of the domain come from the catalog in l10n.
void main() {
  Iterable<String> imports(String folder) => [
    for (final f in Directory(folder).listSync(recursive: true))
      if (f is File && f.path.endsWith('.dart'))
        for (final line in f.readAsLinesSync())
          if (line.startsWith('import ')) '${f.path}: $line',
  ];

  test('every source file of a layer is in a module', () {
    for (final layer in ['lib/domain', 'lib/data', 'lib/ui']) {
      expect(Directory(layer).listSync().whereType<File>(), isEmpty);
    }
  });

  test('the domain stays apart from data and screens', () {
    expect(
      imports('lib/domain').where(
        (i) =>
            RegExp(r"\.\./data/|\.\./ui/|material_ui|package:flutter/|dart:io")
                .hasMatch(i),
      ),
      isEmpty,
    );
  });

  test('data does not reach into the screens', () {
    expect(imports('lib/data').where((i) => i.contains('../ui/')), isEmpty);
  });
}
