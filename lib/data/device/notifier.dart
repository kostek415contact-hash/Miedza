import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../domain/fields/models.dart' show formatDate;
import '../../domain/office/reminders.dart';
import '../../l10n/strings.dart';
import '../core/farm.dart';

/// Where notifications go; replaced in tests.
abstract class NotificationSink {
  /// Asks the system for the permission, when it has not been given yet.
  Future<bool> permit();

  /// Drops what was waiting and schedules [list] instead.
  Future<void> replace(List<Reminder> list);

  Future<void> showNow(String title, String body);
}

String reminderTitle(int daysLeft) => t(
  switch (daysLeft) {
    < 0 => 'notify.late',
    0 => 'notify.today',
    1 => 'notify.tomorrow',
    _ => 'notify.days',
  },
  {'days': daysLeft},
);

/// Notifications of an Android phone. Times are not exact: Android may show
/// them some minutes later, which needs no alarm permission.
class PhoneNotifications implements NotificationSink {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  static bool get supported => !kIsWeb && Platform.isAndroid;

  Future<void> _init() => _ready ??= _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_notify'),
    ),
  );

  NotificationDetails _details(String body) => NotificationDetails(
    android: AndroidNotificationDetails(
      'deadlines',
      t('notify.channel'),
      importance: Importance.high,
      priority: Priority.high,
      styleInformation: BigTextStyleInformation(body),
    ),
  );

  @override
  Future<bool> permit() async {
    await _init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> replace(List<Reminder> list) async {
    await _init();
    await _plugin.cancelAllPendingNotifications();
    for (final r in list) {
      // the time may have passed while the earlier ones were being set
      if (!r.at.isAfter(DateTime.now())) continue;
      final body = '${t(r.date.key, r.date.args)} (${formatDate(r.date.date)})';
      await _plugin.zonedSchedule(
        id: r.id,
        title: reminderTitle(r.daysLeft),
        body: body,
        // an instant; the local hour is already part of it
        scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
        notificationDetails: _details(body),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  @override
  Future<void> showNow(String title, String body) async {
    await _init();
    await _plugin.show(
      id: 0,
      title: title,
      body: body,
      notificationDetails: _details(body),
    );
  }
}

/// Keeps the scheduled notifications in step with the records.
class Notifier {
  Notifier(this.farm, this.sink, {this.wait = const Duration(seconds: 2)});

  final Farm farm;
  final NotificationSink sink;

  /// Several changes in a row are scheduled once.
  final Duration wait;
  Timer? _timer;
  Future<void> _last = Future.value();
  bool _asked = false;

  void start() {
    farm.addListener(refresh);
    refresh();
  }

  void refresh() {
    _timer?.cancel();
    _timer = Timer(wait, () => _last = _last.then((_) => _apply()));
  }

  Future<void> _apply() async {
    try {
      final list = farm.reminders;
      if (list.isNotEmpty && !_asked) {
        _asked = true;
        await sink.permit();
      }
      await sink.replace(list);
    } catch (e) {
      // a phone that refuses must not stop the app
      debugPrint('notifications: $e');
    }
  }

  void dispose() {
    farm.removeListener(refresh);
    _timer?.cancel();
  }
}
