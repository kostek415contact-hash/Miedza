import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/device/notifier.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/office/deadlines.dart';
import 'package:miedza/domain/office/reminders.dart';
import 'package:miedza/ui/settings/notify_page.dart';

class _Sink implements NotificationSink {
  List<Reminder>? scheduled;
  int asked = 0;
  final shown = <String>[];

  @override
  Future<bool> permit() async {
    asked++;
    return true;
  }

  @override
  Future<void> replace(List<Reminder> list) async => scheduled = list;

  @override
  Future<void> showNow(String title, String body) async => shown.add(title);
}

void main() {
  final now = DateTime(2027, 4, 10, 12);

  test('lead times depend on the kind of date; the past is left out', () {
    final list = reminders(
      now: now,
      settings: const NotifySettings(),
      dates: [
        Deadline(DateTime(2027, 4, 11), 'due.census'),
        Deadline(DateTime(2027, 5, 17), 'due.application_end', {'year': 2027}),
        Deadline(DateTime(2027, 4, 12), 'due.harvest', {'name': 'żyto'}),
      ],
    );
    expect(
      [for (final r in list) (r.at, r.daysLeft)],
      [
        // the reminder a day before the census was due this morning
        (DateTime(2027, 4, 11, 7), 0),
        (DateTime(2027, 4, 12, 7), 0),
        (DateTime(2027, 5, 10, 7), 7),
        (DateTime(2027, 5, 16, 7), 1),
      ],
    );
    expect(list.map((r) => r.id).toSet(), hasLength(4));
  });

  test('an unsent report is reminded of the next morning', () {
    final late = Deadline(DateTime(2027, 4, 1), 'due.report', {'name': 'PL1'});
    final one = reminders(
      now: now,
      settings: const NotifySettings(),
      dates: [late],
    ).single;
    expect((one.at, one.daysLeft), (DateTime(2027, 4, 11, 7), -1));
    expect(reminderTitle(one.daysLeft), 'Termin minął');
  });

  test('switches and the limit', () {
    final dates = [
      for (var i = 0; i < 50; i++)
        Deadline(DateTime(2027, 6, 1 + i), 'due.other', {'name': '$i'}),
    ];
    List<Reminder> run(NotifySettings s) =>
        reminders(now: now, settings: s, dates: dates);
    expect(run(const NotifySettings()), hasLength(60));
    expect(run(const NotifySettings(other: false)), isEmpty);
    expect(run(const NotifySettings(on: false)), isEmpty);
  });

  test('settings stay with the farm', () {
    final store = Store.memory();
    Farm(store).setNotify(const NotifySettings(hour: 6, money: false));
    final again = Farm(store).notify;
    expect((again.hour, again.money, again.on), (6, false, true));
  });

  testWidgets('the notifier follows changes of the farm', (tester) async {
    final farm = Farm(Store.memory(), clock: () => now);
    final sink = _Sink();
    final notifier = Notifier(farm, sink)..start();
    await tester.pump(const Duration(seconds: 3));
    // the application window of this and the next year
    expect(sink.scheduled, isNotEmpty);
    expect(sink.asked, 1);
    farm.setNotify(const NotifySettings(on: false));
    await tester.pump(const Duration(seconds: 3));
    expect(sink.scheduled, isEmpty);
    notifier.dispose();
  });

  testWidgets('the page sends a test notification', (tester) async {
    final sink = _Sink();
    await tester.pumpWidget(
      MaterialApp(
        home: NotifyPage(farm: Farm(Store.memory()), sink: sink),
      ),
    );
    final button = find.text('Wyślij próbne powiadomienie');
    await tester.scrollUntilVisible(button, 200);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(sink.shown, ['Próbne powiadomienie']);
  });
}
