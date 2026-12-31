import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/device/device_security.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/data/sync/sync.dart';

/// Stands in for secret-tool: one file for each name.
const _fake = r"""
#!/bin/sh
dir=$(dirname "$0")
[ -e "$dir/locked" ] && exit 1
for last; do :; done
case "$1" in
  store) cat > "$dir/$last" ;;
  lookup) cat "$dir/$last" ;;
  clear) rm -f "$dir/$last" ;;
esac
""";

void main() {
  late Directory dir;
  late DeviceSecurity security;

  setUp(() {
    if (!Platform.isLinux) return;
    dir = Directory.systemTemp.createTempSync('miedza-keys');
    final tool = File('${dir.path}/secret-tool')
      ..writeAsStringSync(_fake.trimLeft());
    Process.runSync('chmod', ['+x', tool.path]);
    security = DeviceSecurity(keyringTool: tool.path);
  });
  tearDown(() {
    if (Platform.isLinux) dir.deleteSync(recursive: true);
  });

  test('the database keeps only the name of the secret', () async {
    final stored = await security.seal('top secret', slot: 'sync-a');
    expect(stored, 'l1:sync-a');
    expect(await security.open(stored), 'top secret');
    await security.forget(stored);
    expect(await security.open(stored), '');
  }, skip: !Platform.isLinux);

  test('without the tool the value stays as it is', () async {
    const none = DeviceSecurity(keyringTool: '/nowhere/secret-tool');
    expect(await none.seal('top secret'), 'top secret');
  }, skip: !Platform.isLinux);

  test('a locked keyring does not log out', () async {
    final farm = Farm(Store.memory());
    farm.store.setLocal('token', 'top secret');
    await Sync(farm, security: security).unlock();
    expect(farm.store.local('token'), startsWith('l1:sync-'));

    File('${dir.path}/locked').createSync();
    final later = Sync(farm, security: security);
    await expectLater(later.unlock(), throwsFormatException);
    expect(later.loggedIn, isTrue);

    File('${dir.path}/locked').deleteSync();
    await later.unlock();
    expect(later.token, 'top secret');
    farm.store.close();
  }, skip: !Platform.isLinux);
}
