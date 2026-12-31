import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/device/device_security.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/sync/server_api.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/data/sync/sync.dart';
import 'package:miedza/ui/home/lock_gate.dart';

class _Keys extends DeviceSecurity {
  const _Keys({this.lost = false});

  final bool lost;

  @override
  bool get available => true;

  @override
  Future<String> seal(String value, {String slot = 'secret'}) async =>
      'k1:${value.split('').reversed.join()}';

  @override
  Future<String> open(String stored) async =>
      lost ? '' : stored.substring(3).split('').reversed.join();
}

void main() {
  test('a token left in clear is sealed, a lost key logs out', () async {
    final farm = Farm(Store.memory());
    farm.store.setLocal('token', 'secret');
    final sync = Sync(farm, security: const _Keys());
    await sync.unlock();
    expect(farm.store.local('token'), 'k1:terces');
    expect(sync.token, 'secret');

    final other = Sync(farm, security: const _Keys(lost: true));
    expect(other.loggedIn, isTrue);
    expect(other.token, '');
    await other.unlock();
    expect(other.loggedIn, isFalse);
    farm.store.close();
  });

  test('a PIN is stored as a salted hash', () {
    final stored = hashPin('2580');
    expect(stored.contains('2580'), isFalse);
    expect(stored, isNot(hashPin('2580')));
    expect(pinMatches('2580', stored), isTrue);
    expect(pinMatches('2581', stored), isFalse);
    expect(validPin('123'), isFalse);
  });

  test('Tailscale addresses work without https', () {
    expect(isLocalHost('100.101.5.7'), isTrue);
    expect(isLocalHost('box.tail1234.ts.net'), isTrue);
    expect(isLocalHost('100.200.0.1'), isFalse);
  });

  testWidgets('the PIN uncovers the app', (tester) async {
    final farm = Farm(Store.memory());
    farm.store.setLocal('pin', hashPin('2580'));
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => LockGate(farm: farm, child: child!),
        home: const Text('inside'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('inside'), findsNothing);
    await tester.enterText(find.byType(TextField), '1111');
    await tester.tap(find.text('Odblokuj'));
    await tester.pumpAndSettle();
    expect(find.text('Zły PIN'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '2580');
    await tester.tap(find.text('Odblokuj'));
    await tester.pumpAndSettle();
    expect(find.text('inside'), findsOneWidget);
    farm.store.close();
  });
}
