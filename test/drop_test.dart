import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/ui/money/document_form.dart';

void main() {
  testWidgets('a file dropped on the window is attached', (tester) async {
    if (!Platform.isLinux) return;
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('miedza-drop');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/faktura.pdf')..writeAsBytesSync([37, 80]);
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 4, 12));
    await tester.pumpWidget(MaterialApp(home: DocumentForm(farm: farm)));
    expect(find.text('Upuść tu zdjęcie lub PDF'), findsOneWidget);
    // what the runner sends for a drop
    await tester.runAsync(() async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'miedza/drop',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('files', ['${dir.path}/notes.txt', file.path]),
        ),
        (_) {},
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('PDF'), findsWidgets);
    expect(find.text('Załączony plik PDF.'), findsOneWidget);
  });
}
