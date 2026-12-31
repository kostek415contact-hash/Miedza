import 'deadlines.dart';

/// Which dates the phone reminds of, and at what time of day. Kept per device.
class NotifySettings {
  const NotifySettings({
    this.on = true,
    this.animals = true,
    this.money = true,
    this.harvest = true,
    this.checks = true,
    this.other = true,
    this.hour = 7,
    this.minute = 0,
  });

  factory NotifySettings.fromJson(Map<String, Object?>? j) => NotifySettings(
    on: j?['on'] as bool? ?? true,
    animals: j?['animals'] as bool? ?? true,
    money: j?['money'] as bool? ?? true,
    harvest: j?['harvest'] as bool? ?? true,
    checks: j?['checks'] as bool? ?? true,
    other: j?['other'] as bool? ?? true,
    hour: j?['hour'] as int? ?? 7,
    minute: j?['minute'] as int? ?? 0,
  );

  final bool on, animals, money, harvest, checks, other;
  final int hour, minute;

  Map<String, Object?> toJson() => {
    'on': on,
    'animals': animals,
    'money': money,
    'harvest': harvest,
    'checks': checks,
    'other': other,
    'hour': hour,
    'minute': minute,
  };

  NotifySettings copyWith({
    bool? on,
    bool? animals,
    bool? money,
    bool? harvest,
    bool? checks,
    bool? other,
    int? hour,
    int? minute,
  }) => NotifySettings(
    on: on ?? this.on,
    animals: animals ?? this.animals,
    money: money ?? this.money,
    harvest: harvest ?? this.harvest,
    checks: checks ?? this.checks,
    other: other ?? this.other,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
  );
}

/// One notification: when to show it, the date it is about and how many days
/// ahead of it that is (negative once the date has passed).
class Reminder {
  const Reminder(this.at, this.date, this.daysLeft);

  final DateTime at;
  final Deadline date;
  final int daysLeft;

  /// The same date and lead time always get the same number, so a repeated
  /// notification replaces the earlier one (FNV-1a).
  int get id {
    final text = '${date.date}|${date.key}|${date.args}|$daysLeft';
    var hash = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash & 0x7fffffff;
  }
}

/// How many days ahead to remind of a date; empty when switched off.
List<int> _leads(String key, NotifySettings s) => switch (key) {
  'due.report' || 'due.census' => s.animals ? const [1, 0] : const [],
  'due.application_start' ||
  'due.application_end' ||
  'due.call_start' ||
  'due.call_end' => s.money ? const [7, 1] : const [],
  'due.harvest' => s.harvest ? const [0] : const [],
  'due.krus' ||
  'due.tax' ||
  'due.excise_end' ||
  'due.policy' ||
  'due.buyer' => s.money ? const [7, 1] : const [],
  'due.damage' => s.other ? const [2, 0] : const [],
  'due.backup' => s.checks ? const [0] : const [],
  'due.excise_open' => s.money ? const [0] : const [],
  // from this day on something is allowed: said on the day itself
  'due.catch_open' ||
  'due.catch_mulch' ||
  'due.catch_free' ||
  'due.pollinators_free' ||
  'due.straw' => s.other ? const [0] : const [],
  'due.dose' => s.animals ? const [0] : const [],
  _ when key.startsWith('due.herd_') => s.animals ? const [7, 1] : const [],
  'due.sprayer' ||
  'due.newSprayer' ||
  'due.training' ||
  'due.soil' => s.checks ? const [30, 1] : const [],
  _ => s.other ? const [7, 1] : const [],
};

/// The notifications to schedule: those after [now], soonest first, at most
/// [limit] (Android caps the number of alarms of an app).
List<Reminder> reminders({
  required DateTime now,
  required List<Deadline> dates,
  required NotifySettings settings,
  int limit = 60,
}) {
  if (!settings.on) return const [];
  DateTime at(DateTime day, int before) => DateTime(
    day.year,
    day.month,
    day.day - before,
    settings.hour,
    settings.minute,
  );
  final today = DateTime(now.year, now.month, now.day);
  final out = <Reminder>[];
  for (final d in dates) {
    final leads = _leads(d.key, settings);
    for (final days in leads) {
      final when = at(d.date, days);
      if (when.isAfter(now)) out.add(Reminder(when, d, days));
    }
    // a report that was not sent is reminded of again, at the next hour
    if (d.key == 'due.report' && leads.isNotEmpty && d.date.isBefore(today)) {
      var when = at(today, 0);
      if (!when.isAfter(now)) when = at(today, -1);
      out.add(Reminder(when, d, -1));
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out.length > limit ? out.sublist(0, limit) : out;
}
