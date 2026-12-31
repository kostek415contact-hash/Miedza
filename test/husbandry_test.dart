import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/core/duties.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/husbandry.dart';
import 'package:miedza/data/device/phone_widget.dart';
import 'package:miedza/data/core/sample.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/office/business.dart';
import 'package:miedza/domain/office/checks.dart';
import 'package:miedza/domain/animals/herd.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/ui/animals/animal_qr.dart';

void main() {
  Farm make() => Farm(Store.memory(), clock: () => DateTime(2026, 6, 15));

  test('milk of a day is corrected, not doubled, and averaged', () {
    final f = make();
    f.saveReading('milk', 'a', DateTime(2026, 6, 1, 7), 20);
    f.saveReading('milk', 'a', DateTime(2026, 6, 1, 19), 22);
    f.saveReading('milk', 'a', DateTime(2026, 6, 10), 18);
    f.saveReading('milk', 'a', DateTime(2026, 1, 1), 100);
    expect(f.readings('milk'), hasLength(3));
    expect(averageMilk(f.readings('milk'), f.today), 20);
    expect(averageMilk(const [], f.today), isNull);
  });

  test('daily gain needs two days', () {
    final f = make();
    f.saveReading('weigh', 'a', DateTime(2026, 3, 1), 100);
    expect(dailyGain(f.readings('weigh')), isNull);
    f.saveReading('weigh', 'a', DateTime(2026, 4, 30), 160);
    expect(dailyGain(f.readings('weigh')), 1);
  });

  test('a treated animal is not for sale until the period ends', () {
    final f = make();
    f.saveTreating(
      Treating(
        id: 't',
        animal: 'a',
        date: DateTime(2026, 6, 10),
        what: 'mastitis',
        meatDays: 10,
        milkHours: 48,
      ),
    );
    expect(f.withdrawalUntil('a', f.today), DateTime(2026, 6, 20));
    expect(f.withdrawalUntil('a', f.today, milk: true), isNull);
    expect(f.withdrawalUntil('a', DateTime(2026, 6, 21)), isNull);
    expect(f.withdrawalUntil('b', f.today), isNull);
  });

  test('a code on a stall finds its animal', () {
    final f = make();
    const cow = Animal(id: 'x1', kind: HerdKind.cow, tag: 'PL1');
    f.saveAnimal(cow);
    expect(animalOfCode(f, animalCode(cow))?.id, 'x1');
    expect(animalOfCode(f, '5901234123457'), isNull);
    expect(f.animalByTag('PL1')?.id, 'x1');
  });

  test('the sample farm comes and goes without a trace', () {
    final f = make();
    expect(f.mayLoadSample, isTrue);
    f.loadSample();
    expect(f.hasSample, isTrue);
    expect(f.mayLoadSample, isFalse);
    expect(f.parcels, hasLength(2));
    expect(f.animals, hasLength(2));
    f.removeSample();
    expect(f.parcels, isEmpty);
    expect(f.crops, isEmpty);
    expect(f.animals, isEmpty);
    expect(f.mayLoadSample, isTrue);
  });

  test('a backup is tried without touching the data', () {
    final f = make();
    f.saveParcel(const Parcel(id: 'p', number: '1', area: 100));
    final dir = Directory.systemTemp.createTempSync('miedza-test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/k.db')..writeAsBytesSync(f.store.snapshot());
    expect(Store.tryBackup(file.path), greaterThan(0));
    expect(f.parcels, hasLength(1));
    final bad = File('${dir.path}/x.db')..writeAsStringSync('no database');
    expect(() => Store.tryBackup(bad.path), throwsA(anything));
  });

  test('the trial of the backup comes back every three months', () {
    final f = make();
    expect(f.backupCheckDue, DateTime(2026, 7));
    f.store.setLocal('backup_checked', '2026-06-15');
    expect(f.backupCheckDue, DateTime(2026, 9, 15));
  });

  test('the widget gets the dates and the words', () {
    final f = make();
    f.saveParcel(const Parcel(id: 'p', number: '1', area: 100));
    expect(widgetData(f), allOf(contains('"items"'), contains('dziś')));
  });

  test('the last price of a thing bought', () {
    final f = make();
    for (final (id, day, value, sale) in [
      ('1', 1, 100.0, false),
      ('2', 5, 150.0, false),
      ('3', 9, 999.0, true),
    ]) {
      f.savePaper(
        Paper(
          id: id,
          kind: PaperKind.receipt,
          date: DateTime(2026, 6, day),
          sale: sale,
          lines: [
            Line(
              name: 'Saletra',
              category: Category.fertiliser,
              quantity: 50,
              value: value,
            ),
          ],
        ),
      );
    }
    expect(f.lastPrice('saletra', 'kg')?.price, 3);
    expect(f.lastPrice('saletra', 'l'), isNull);
  });

  test('the hour of now as the forms take it', () {
    expect(timeNow(DateTime(2026, 1, 1, 7, 5)), '07:05');
  });
}
