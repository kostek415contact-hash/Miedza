import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/system/crdt.dart';

void main() {
  String state(Store s) => canonicalJson({
    for (final kind in ['crop', 'treatment']) kind: s.all(kind),
  });

  test('any order of the same changes gives the same records', () {
    for (var seed = 0; seed < 60; seed++) {
      final random = Random(seed);
      final devices = List.generate(3, (_) => Store.memory());
      final log = <ChangeSet>[];
      void exchange(Store s) {
        // duplicates and any order, as a bad network would give them
        final some = [...log, ...log.take(random.nextInt(log.length + 1))]
          ..shuffle(random);
        s.receive(some, onServer: true);
      }

      for (var step = 0; step < 40; step++) {
        final s = devices[random.nextInt(3)];
        final rid = 'r${random.nextInt(3)}';
        switch (random.nextInt(5)) {
          case 0:
            s.put('crop', rid, {
              'name': 'n${random.nextInt(4)}',
              'parts': [
                for (var i = 0; i < random.nextInt(3); i++)
                  {'parcel_id': 'p${random.nextInt(4)}', 'area': i},
              ],
            });
          case 1:
            s.put('treatment', rid, {'dose': random.nextInt(9)});
          case 2:
            s.delete('crop', rid);
          case 3:
            log.addAll(s.unsent());
            for (final c in s.unsent()) {
              s.markSent(c.cid);
            }
          case 4:
            if (log.isNotEmpty) exchange(s);
        }
      }
      for (final s in devices) {
        log.addAll(s.unsent());
      }
      for (final s in devices) {
        exchange(s);
      }
      expect(
        {for (final s in devices) state(s)},
        hasLength(1),
        reason: '$seed',
      );
      for (final s in devices) {
        s.close();
      }
    }
  });

  test('items added to one list on two devices are all kept', () {
    final a = Store.memory(), b = Store.memory();
    Map<String, Object?> crop(List<String> parcels) => {
      'parts': [
        for (final p in parcels) {'parcel_id': p, 'area': 1},
      ],
    };
    a.put('crop', 'c', crop(['1']));
    b.receive(a.unsent(), onServer: true);
    a.put('crop', 'c', crop(['1', '2']));
    b.put('crop', 'c', crop(['1', '3']));
    b.receive(a.unsent(), onServer: true);
    final parts = b.all('crop')['c']!['parts'] as List;
    expect({for (final p in parts) (p as Map)['parcel_id']}, {'1', '2', '3'});
    expect(b.conflicts(), isEmpty);
    a.close();
    b.close();
  });

  test('a clock set back does not lose a later change', () {
    const ahead = '9000000000000-0000-a';
    expect(Hlc.next(ahead, 5, 'b').compareTo(ahead), greaterThan(0));
  });
}
