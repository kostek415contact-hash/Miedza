import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/maps/hedge.dart';

void main() {
  const soon = Duration(milliseconds: 20);

  test('a second question answers when the first one hangs', () async {
    var asked = 0;
    final found = await hedged(() {
      asked++;
      return asked == 1 ? Completer<int>().future : Future.value(asked);
    }, after: soon);
    expect(found, 2);
  });

  test('gives up with the error after the last question', () async {
    var asked = 0;
    await expectLater(
      hedged<int>(() async => throw StateError('${++asked}'), after: soon),
      throwsStateError,
    );
    expect(asked, 3);
  });
}
