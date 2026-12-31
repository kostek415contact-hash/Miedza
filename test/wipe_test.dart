import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/core/store.dart';

void main() {
  test('a wipe keeps the settings, a copy and the pictures aside', () {
    final dir = Directory.systemTemp.createTempSync('miedza-wipe');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = Store.open('${dir.path}/a.db');
    store
      ..put('parcel', 'p', {'number': '1', 'area': 100})
      ..put('setting', 's', {'theme': 'x'});
    File('${store.photoDir}/a.jpg')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1]);

    store.wipe();

    expect(store.all('parcel'), isEmpty);
    expect(store.all('setting'), isNotEmpty);
    expect(store.unsent(), isEmpty);
    expect(File('${dir.path}/before-wipe.db').existsSync(), isTrue);
    expect(File('${dir.path}/photos-before-wipe/a.jpg').existsSync(), isTrue);
    expect(Directory(store.photoDir!).existsSync(), isFalse);
    store.close();
  });
}
