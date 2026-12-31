import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' hide Category;

import '../../domain/system/accounts.dart';
import '../../domain/animals/animals.dart';
import '../../domain/office/application_info.dart';
import '../../domain/office/business.dart';
import '../../domain/office/deadlines.dart';
import '../../domain/records/fert_plan.dart';
import '../../domain/records/field_work.dart';
import '../../domain/animals/herd.dart';
import '../../domain/fields/models.dart';
import '../../domain/records/other_use.dart';
import '../../domain/fields/photo.dart';
import '../../domain/records/preset.dart';
import '../../domain/office/reminders.dart' as rem;
import '../../domain/office/reminders.dart';
import '../../domain/office/schemes.dart';
import '../../domain/fields/soil.dart';
import '../../domain/records/treatment.dart';
import 'schedule.dart';
import 'store.dart';
import 'duties.dart';

part 'farm_records.dart';
part 'farm_herd.dart';
part 'farm_dates.dart';

/// Application state: parcels, crops and settings, backed by [Store].
class Farm extends ChangeNotifier {
  Farm(this.store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    _loadSettings();
  }

  void _loadSettings() {
    final saved = store.all('setting')['app'];
    season = saved?['season'] as int? ?? _clock().year;
    theme = saved?['theme'] as String? ?? 'forest';
    autoUpdate = saved?['autoUpdate'] as bool? ?? true;
    bigText = saved?['bigText'] as bool? ?? false;
    motion = saved?['motion'] as bool? ?? true;
    water = saved?['water'] as String? ?? '200';
    agencyAddress = saved?['agencyAddress'] as String? ?? '';
    rotationCrops = {
      for (final k in saved?['rotationCrops'] as List? ?? const []) '$k',
    };
    rotationBreaks = {
      for (final e in (saved?['rotationBreaks'] as Map? ?? const {}).entries)
        '${e.key}': e.value as int,
    };
    tank = saved?['tank'] as String? ?? '';
    seeder = saved?['seeder'] as String? ?? '';
    sprayWidth = saved?['sprayWidth'] as String? ?? '';
    header = saved?['header'] as String? ?? '';
    notify = NotifySettings.fromJson(
      (saved?['notify'] as Map?)?.cast<String, Object?>(),
    );
  }

  /// What the account of this device may add or change. The server has the
  /// last word; this only keeps the app from offering what it would refuse.
  bool can(String kind) {
    final role = store.local('role');
    if (role.isEmpty || role == 'owner') return true;
    return store.local('grants').split(',').contains(kind);
  }

  bool get isOwner => can('_owner');

  bool mayRemove(String kind) =>
      can(kind) && (can('_delete') || can('d:$kind'));

  /// Whether the account gets such records at all.
  bool sees(String kind) {
    if (isOwner) return true;
    final grants = store.local('grants').split(',');
    if (kind == 'document') {
      return grants.contains('_money') || grants.contains('document');
    }
    if (store.local('role') == 'viewer') return true;
    // a server from before the levels names nothing: everything is shown
    return grants.contains('v:$kind') || !grants.any((g) => g.startsWith('v:'));
  }

  /// Invoices, the warehouse, costs and prices.
  bool get seesMoney => sees('document');

  final Store store;
  final DateTime Function() _clock;
  late int season;
  late String theme;
  late bool autoUpdate;

  /// Larger letters, and whether the pictures may move.
  late bool bigText, motion;

  /// Crops to propose in the rotation; empty means those grown so far.
  late Set<String> rotationCrops;

  /// Breaks in years by the name of a crop group.
  late Map<String, int> rotationBreaks;

  void setRotationBreaks(Map<String, int> breaks) {
    rotationBreaks = breaks;
    _saveSettings();
  }

  void setRotationCrops(Set<String> value) {
    rotationCrops = value;
    _saveSettings();
  }

  late NotifySettings notify;

  /// Spray liquid in litres per hectare and the sprayer's tank, as typed.
  late String water, tank;

  /// Working widths of the drill and the sprayer in metres, as typed.
  late String seeder, sprayWidth, header;

  /// Where the declared crops are asked for, if not at the usual address;
  /// "{year}" stands for the year.
  late String agencyAddress;

  DateTime get today {
    final now = _clock();
    return DateTime(now.year, now.month, now.day);
  }

  /// The parcels which exist now.
  List<Parcel> get parcels => [
    for (final p in allParcels)
      if (p.retired == null) p,
  ];

  /// The records of a kind as objects, made again only after a change.
  final _made = <String, (Object, List<Object>)>{};

  /// A copy, so that the caller may sort it.
  List<T> _records<T extends Object>(
    String kind,
    T Function(String id, Map<String, Object?> json) read, [
    int Function(T, T)? order,
  ]) {
    final raw = store.all(kind);
    var made = _made[kind];
    if (made == null || !identical(made.$1, raw)) {
      final list = [for (final e in raw.entries) read(e.key, e.value)];
      if (order != null) list.sort(order);
      made = _made[kind] = (raw, list);
    }
    return List<T>.from(made.$2);
  }

  final _grouped = <String, (Object, Map<String, List<Object>>)>{};

  /// The records of a kind by the crop they belong to, in the order of
  /// [list]; grouped again only after a change.
  Map<String, List<T>> _byCrop<T extends Object>(
    String kind,
    List<T> Function() list,
    String Function(T) crop,
  ) {
    final raw = store.all(kind);
    var made = _grouped[kind];
    if (made == null || !identical(made.$1, raw)) {
      final out = <String, List<T>>{};
      for (final x in list()) {
        (out[crop(x)] ??= <T>[]).add(x);
      }
      made = _grouped[kind] = (raw, out);
    }
    return made.$2 as Map<String, List<T>>;
  }

  /// Also the split and merged ones, which earlier records point at.
  List<Parcel> get allParcels => _records(
    'parcel',
    Parcel.fromJson,
    (a, b) => a.number.compareTo(b.number),
  );

  List<Crop> get crops => _records('crop', Crop.fromJson, (a, b) {
    final byLabel = a.plotLabel.compareTo(b.plotLabel);
    return byLabel != 0 ? byLabel : a.name.compareTo(b.name);
  });

  /// Newest first.
  List<Treatment> get treatments => _records(
    'treatment',
    Treatment.fromJson,
    (a, b) => b.date.compareTo(a.date),
  );

  /// A crop and the crops it was split or merged from.
  Set<String> idsOf(String cropId) => {cropId, ...?_crop(cropId)?.origin};

  (Object, Map<String, Crop>)? _cropsById;

  Crop? _crop(String id) {
    final raw = store.all('crop');
    var made = _cropsById;
    if (made == null || !identical(made.$1, raw)) {
      made = _cropsById = (raw, {for (final c in crops) c.id: c});
    }
    return made.$2[id];
  }

  List<Treatment> treatmentsOf(String cropId) {
    final by = _byCrop<Treatment>(
      'treatment',
      () => treatments,
      (x) => x.cropId,
    );
    final ids = idsOf(cropId);
    final out = [for (final id in ids) ...?by[id]];
    // newest first also across the crops it came from
    if (ids.length > 1) out.sort((a, b) => b.date.compareTo(a.date));
    return out;
  }

  void saveTreatment(Treatment x) => _put('treatment', x.id, x.toJson());

  /// A soft delete: the record stays in the database.
  void deleteTreatment(String id) {
    store.delete('treatment', id);
    _changed();
  }

  /// Replaces all data with a backup made by the app.
  void restore(String path) {
    store.restore(path);
    _loadSettings();
    _changed();
  }

  /// After data arrived from the server.
  void reload() => _changed();

  /// Empties this device; see [Store.wipe].
  void wipe() {
    store.wipe();
    reload();
  }

  late Schedule? schedule = store.callsFile == null
      ? null
      : Schedule.load(File(store.callsFile!));
  String? scheduleError;
  bool scheduleBusy = false;

  /// Reads the ARiMR schedule again. Unless [force]d, at most once a day.
  /// On failure the previous dates stay.
  Future<void> refreshSchedule({bool force = false}) async {
    final old = schedule;
    if (scheduleBusy ||
        !force &&
            old != null &&
            today.difference(old.fetched) < const Duration(days: 1)) {
      return;
    }
    scheduleBusy = true;
    scheduleError = null;
    _changed();
    try {
      final next = Schedule.after(old, await fetchCalls(), today);
      schedule = next;
      if (store.callsFile case final path?) next.save(File(path));
    } catch (e) {
      scheduleError = '$e';
    }
    scheduleBusy = false;
    _changed();
  }

  /// The stored rule of a crop (`crop:key`), a parcel (`parcel:id`) or the
  /// whole farm (`farm`).
  Map<String, Object?> rotationRule(String id) =>
      store.all('rotation_rule')[id] ?? const {};

  /// Changes the named values of a rule; empty ones are removed.
  void setRotationRule(String id, Map<String, Object?> changes) {
    final data = {...rotationRule(id), ...changes}
      ..removeWhere(
        (_, v) => v == null || v == '' || v is Iterable && v.isEmpty,
      );
    _rule(id, data);
  }

  /// Crops the farmer does not want on a parcel; the hints say so.
  Set<String> bannedOn(String parcel) => {
    for (final k in rotationRule('parcel:$parcel')['banned'] as List? ?? [])
      '$k',
  };

  void setBanned(String parcel, Set<String> banned) =>
      setRotationRule('parcel:$parcel', {'banned': banned.toList()});

  void _rule(String id, Map<String, Object?> data) {
    if (data.isNotEmpty) {
      _put('rotation_rule', id, data);
    } else {
      store.delete('rotation_rule', id);
      _changed();
    }
  }

  (Object, Object, List<Animal>)? _animals;

  /// Removes the records whose id starts with [prefix] and the field records
  /// of crops with such an id.
  void removeStartingWith(String prefix) {
    for (final kind in [
      'parcel',
      'crop',
      'work',
      'treatment',
      'fertilisation',
      'building',
      'animal',
      'vet_treatment',
    ]) {
      for (final e in store.all(kind).entries.toList()) {
        if (e.key.startsWith(prefix) ||
            '${e.value['crop_id'] ?? ''}'.startsWith(prefix) ||
            '${e.value['animal'] ?? ''}'.startsWith(prefix)) {
          store.delete(kind, e.key);
        }
      }
    }
    _changed();
  }

  void saveParcel(Parcel p) => _put('parcel', p.id, p.toJson());

  void saveCrop(Crop c) => _put('crop', c.id, c.toJson());

  /// A parcel with any crop, also a finished one, is part of the records and
  /// cannot be removed.
  bool canDeleteParcel(String id) =>
      !crops.any((c) => c.parts.any((p) => p.parcelId == id));

  void deleteParcel(String id) {
    if (!canDeleteParcel(id)) return;
    store.delete('parcel', id);
    _changed();
  }

  /// Finished crops are history; anything done on a crop is part of the records.
  /// Drops a crop which has become a part of another one. Its records stay and
  /// are reached through [Crop.origin]; planned works go.
  void removeMerged(Crop c) {
    for (final w in worksOf(c.id)) {
      if (!w.done) store.delete('work', w.id);
    }
    store.delete('crop', c.id);
    _changed();
  }

  bool canDeleteCrop(Crop c) =>
      !c.ended &&
      treatmentsOf(c.id).isEmpty &&
      !fertilisations.any((f) => f.cropId == c.id) &&
      !worksOf(c.id).any((w) => w.done);

  void deleteCrop(Crop c) {
    if (!canDeleteCrop(c)) return;
    for (final w in worksOf(c.id)) {
      store.delete('work', w.id);
    }
    store.delete('crop', c.id);
    _changed();
  }

  void setSeason(int value) {
    season = value;
    _saveSettings();
  }

  void setTheme(String value) {
    theme = value;
    _saveSettings();
  }

  void setNotify(NotifySettings value) {
    notify = value;
    _saveSettings();
  }

  void setBigText(bool value) {
    bigText = value;
    _saveSettings();
  }

  void setMotion(bool value) {
    motion = value;
    _saveSettings();
  }

  void setAutoUpdate(bool value) {
    autoUpdate = value;
    _saveSettings();
  }

  /// Does not notify: it is saved while the user types.
  void setSprayer({required String water, required String tank}) {
    this.water = water;
    this.tank = tank;
    store.put('setting', 'app', _settings());
  }

  /// Does not notify: it is saved while the user types.
  void setHeader(String value) {
    header = value;
    _saveSettings();
  }

  double? get headerWidth => double.tryParse(header.replaceAll(',', '.'));

  void setWidths({required String seeder, required String sprayWidth}) {
    this.seeder = seeder;
    this.sprayWidth = sprayWidth;
    store.put('setting', 'app', _settings());
  }

  double? get seederWidth => double.tryParse(seeder.replaceAll(',', '.'));
  double? get sprayerWidth => double.tryParse(sprayWidth.replaceAll(',', '.'));

  void setAgencyAddress(String value) {
    agencyAddress = value;
    _saveSettings();
  }

  void _saveSettings() => _put('setting', 'app', _settings());

  Map<String, Object?> _settings() => {
    'season': season,
    'agencyAddress': agencyAddress,
    'theme': theme,
    'autoUpdate': autoUpdate,
    'bigText': bigText,
    'motion': motion,
    'water': water,
    'rotationCrops': rotationCrops.toList(),
    'rotationBreaks': rotationBreaks,
    'tank': tank,
    'seeder': seeder,
    'header': header,
    'sprayWidth': sprayWidth,
    'notify': notify.toJson(),
  };

  void _changed() => notifyListeners();

  void _put(String kind, String id, Map<String, Object?> data) {
    store.put(kind, id, data);
    _changed();
  }
}
