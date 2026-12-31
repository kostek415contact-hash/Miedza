import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/registers/register_asset.dart';
import 'package:miedza/domain/records/material_dose.dart';
import 'package:miedza/domain/records/other_use.dart';

void main() {
  test('doses per weight, area and volume are read', () {
    String? read(String text) {
      final d = materialDose(text);
      return d == null ? null : '${formatRate(d.value)} ${d.label}';
    }

    expect(
      read('Maksymalna /zalecana dawka: 150 ml/100 kg ziarna'),
      '150 ml/100 kg',
    );
    expect(
      read(
        'Maksymalna dawka: 200 ml środka z dodatkiem 700 ml wody na 100 kg '
        'ziarna.',
      ),
      '200 ml/100 kg',
    );
    expect(read('Maksymalna dawka: 84,0 ml/1 t ziarna'), '84 ml/1000 kg');
    expect(read('Maksymalna dawka: 0,068 g środka/1 m3'), '0,068 g/m³');
    expect(
      read(
        'Maksymalna dawka: 1 litr środka uzupełniony do 10 l wodą na '
        '1000 m2 powierzchni',
      ),
      '1 l/1000 m²',
    );
    expect(read('Maksymalna dawka: 1,5 l/ha'), isNull);
    expect(waterAddition('z dodatkiem - 400-800 ml wody')!.to, 800);
    const rate = DoseRate(200, 'ml', 100, 'kg');
    expect(rate.needed(2, 't'), (value: 4.0, unit: 'l'));
    expect(rate.needed(300, 'kg'), (value: 600.0, unit: 'ml'));
    expect(rate.needed(10, 'm²'), isNull);
  });

  test('the register has seed dressings and storage products', () {
    final all = decodeRegister(
      File('assets/register.json.gz').readAsBytesSync(),
    );
    final seed = materialUses(all.uses, UseKind.seed);
    final rooms = materialUses(all.uses, UseKind.enclosed);
    Set<String> names(Iterable<String> n) => n.toSet();
    final seedNames = names(seed.map((e) => e.$1.product.name));
    final roomNames = names(rooms.map((e) => e.$1.product.name));
    // ignore: avoid_print
    print('seed: $seedNames\nrooms: $roomNames');
    expect(seedNames, contains('Maxim Power'));
    expect(roomNames, contains('Wołek 500 EC'));
    expect(seedNames, isNot(contains('Wołek 500 EC')));
  });
}
