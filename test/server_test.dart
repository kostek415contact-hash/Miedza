import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/sync/lan_search.dart';
import 'package:miedza/data/sync/local_server.dart';
import 'package:miedza/data/sync/pairing.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/data/sync/sync.dart';
import 'package:miedza/data/sync/sync_status.dart';
import 'package:miedza/ui/server/new_server_page.dart';
import 'package:miedza/ui/server/pairing_page.dart';
import 'package:miedza/ui/server/pill_tabs.dart';
import 'package:miedza/ui/settings/sync_page.dart';

void main() {
  test('a pairing code carries the address and the account, nothing else', () {
    final text = pairingText('http://192.168.1.102:8095', 'a@example.com');
    expect(readPairing(text), (
      server: 'http://192.168.1.102:8095',
      email: 'a@example.com',
      secret: '',
    ));
    final one = pairingText(
      'http://192.168.1.102:8095',
      'a@example.com',
      'x_-1',
    );
    expect(readPairing(one)?.secret, 'x_-1');
    expect(readPairing('https://example.com'), isNull);
    expect(readPairing('miedza://pair?server=file:///etc'), isNull);
  });

  test('only home networks are searched', () {
    expect(neighbours(['192.168.1.17']), hasLength(254));
    expect(neighbours(['8.8.8.8', '100.64.0.1']), isEmpty);
  });

  test('the server unit and the checksum of the download', () {
    final unit = serverUnit('/home/jan kowalski/100%/s');
    expect(unit, contains('"/home/jan kowalski/100%%/s/pocketbase" serve'));
    final sum = 'a' * 64;
    expect(checksumOf('$sum  pb.zip\n', 'pb.zip'), sum);
    expect(checksumOf('$sum  pb.zip.sig\n', 'pb.zip'), isNull);
  });

  testWidgets('the server screens open on a phone', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final farm = Farm(Store.memory());
    final status = SyncStatus(Sync(farm), idle: () => true);
    await tester.pumpWidget(MaterialApp(home: SyncPage(status: status)));
    for (final tab in ['Serwer', 'Proxmox', 'Wersje', 'Dane']) {
      await tester.tap(
        find.descendant(of: find.byType(PillTabs), matching: find.text(tab)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(
      MaterialApp(home: NewServerPage(sync: status.sync)),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: QrView('miedza://pair?server=x'))),
    );
    expect(tester.takeException(), isNull);
    farm.store.close();
  });
}
