import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/core/schedule.dart';
import 'package:miedza/domain/system/calls.dart';
import 'package:miedza/domain/office/deadlines.dart';

void main() {
  final calls = parseCalls(
    File('test/fixtures/calls_2026_q4.txt').readAsStringSync(),
  );

  test('the dated calls of the real schedule', () {
    final quality = calls.singleWhere((c) => c.code == 'I.13.4');
    expect(quality.opens, DateTime(2026, 11, 5));
    expect(quality.closes, DateTime(2027, 1, 4));
    expect(quality.name, startsWith('Rozwój współpracy producentów'));
    expect(calls.where((c) => c.forFarms).map((c) => c.code), [
      'I.13.4',
      'I.14.1.2',
    ]);
    expect(calls, hasLength(6));
  });

  test('an unknown layout is an error, not an empty list', () {
    expect(() => parseCalls('nic'), throwsFormatException);
  });

  test('an extended area application moves the deadline', () {
    final area = parseCalls(
      '16. I.5.4 Wsparcie dochodów do kóz 1,22 15 marca 2027 1 czerwca 2027',
    );
    expect(area.single.areaPayment, isTrue);
    final due = deadlines(
      today: DateTime(2027, 4, 1),
      parcels: const {},
      declarations: const [],
      certificates: const [],
      soilTests: const [],
      fertilisations: const [],
      calls: area,
    );
    expect(
      due
          .singleWhere(
            (d) => d.key == 'due.application_end' && d.date.year == 2027,
          )
          .date,
      DateTime(2027, 6, 1),
    );
    expect(due.where((d) => d.key.startsWith('due.call')), isEmpty);
  });

  test('a moved date is remembered and survives the file', () {
    Call call(int day) =>
        Call('I.11', 'Premie', DateTime(2027, 6, 1), DateTime(2027, 7, day));
    final first = Schedule.after(null, [call(30)], DateTime(2027, 5, 1));
    final second = Schedule.after(first, [call(31)], DateTime(2027, 5, 2));
    final third = Schedule.after(second, [call(31)], DateTime(2027, 5, 3));
    expect(third.moved.single.was, DateTime(2027, 7, 30));
    final file = File('${Directory.systemTemp.createTempSync().path}/c.json');
    third.save(file);
    expect(Schedule.load(file)!.moved.single.now, DateTime(2027, 7, 31));
  });

  test('the newest file on the page is taken', () {
    String a(String id, String t) =>
        '<a href="/attachment/$id">Harmonogram - limity-terminy $t<br></a>';
    final url = findSchedule(
      a('old', '2026 IV kwartał') + a('new', '2027 I kwartał'),
      'https://www.gov.pl/web/arimr/x',
    );
    expect('$url', 'https://www.gov.pl/attachment/new');
  });
}
