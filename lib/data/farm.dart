import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' hide Category;

import '../domain/accounts.dart';
import '../domain/animals.dart';
import '../domain/application_info.dart';
import '../domain/business.dart';
import '../domain/deadlines.dart';
import '../domain/fert_plan.dart';
import '../domain/field_work.dart';
import '../domain/herd.dart';
import '../domain/models.dart';
import '../domain/other_use.dart';
import '../domain/photo.dart';
import '../domain/preset.dart';
import '../domain/reminders.dart' as rem;
import '../domain/reminders.dart';
import '../domain/schemes.dart';
import '../domain/soil.dart';
import '../domain/treatment.dart';
import 'schedule.dart';
import 'store.dart';
import 'duties.dart';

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
  late String seeder, sprayWidth;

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
    T Function(String id, Map<String, Object?> json) read,
    int Function(T, T) order,
  ) {
    final raw = store.all(kind);
    var made = _made[kind];
    if (made == null || !identical(made.$1, raw)) {
      final list = [for (final e in raw.entries) read(e.key, e.value)]
        ..sort(order);
      made = _made[kind] = (raw, list);
    }
    return List<T>.from(made.$2);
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
  Set<String> idsOf(String cropId) => {
    cropId,
    ...?crops.where((c) => c.id == cropId).firstOrNull?.origin,
  };

  List<Treatment> treatmentsOf(String cropId) {
    final ids = idsOf(cropId);
    return treatments.where((x) => ids.contains(x.cropId)).toList();
  }

  void saveTreatment(Treatment x) => _put('treatment', x.id, x.toJson());

  /// A soft delete: the record stays in the database.
  void deleteTreatment(String id) {
    store.delete('treatment', id);
    notifyListeners();
  }

  /// Newest first.
  List<OtherUse> get otherUses => [
    for (final e in store.all('other_use').entries)
      OtherUse.fromJson(e.key, e.value),
  ]..sort((a, b) => b.date.compareTo(a.date));

  void saveOtherUse(OtherUse x) => _put('other_use', x.id, x.toJson());

  void deleteOtherUse(String id) {
    store.delete('other_use', id);
    notifyListeners();
  }

  /// Newest first.
  List<SoilTest> get soilTests => [
    for (final e in store.all('soil_test').entries)
      SoilTest.fromJson(e.key, e.value),
  ]..sort((a, b) => b.date.compareTo(a.date));

  void saveSoilTest(SoilTest x) => _put('soil_test', x.id, x.toJson());

  void deleteSoilTest(String id) {
    store.delete('soil_test', id);
    notifyListeners();
  }

  /// Plans by crop id.
  Map<String, FertPlan> get fertPlans => {
    for (final e in store.all('fert_plan').entries)
      e.key: FertPlan.fromJson(e.value),
  };

  void saveFertPlan(String cropId, FertPlan plan) =>
      _put('fert_plan', cropId, plan.toJson());

  /// Newest first.
  List<Fertilisation> get fertilisations => [
    for (final e in store.all('fertilisation').entries)
      Fertilisation.fromJson(e.key, e.value),
  ]..sort((a, b) => b.date.compareTo(a.date));

  void saveFertilisation(Fertilisation f) =>
      _put('fertilisation', f.id, f.toJson());

  void deleteFertilisation(String id) {
    store.delete('fertilisation', id);
    notifyListeners();
  }

  List<Work> worksOf(String cropId) =>
      [for (final e in store.all('work').entries) Work.fromJson(e.key, e.value)]
          .where((w) => w.cropId == cropId)
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));

  void saveWork(Work w) => _put('work', w.id, w.toJson());

  void deleteWork(String id) {
    store.delete('work', id);
    notifyListeners();
  }

  /// Invoices, receipts and stock counts, newest first.
  List<Paper> get papers => [
    for (final e in store.all('document').entries)
      Paper.fromJson(e.key, e.value),
  ]..sort((a, b) => b.date.compareTo(a.date));

  void savePaper(Paper x) => _put('document', x.id, x.toJson());

  void deletePaper(Paper x) => _deleteWithFile('document', x.id, x.file);

  /// Saved sets of one form, by name.
  List<Preset> presets(String form) => [
    for (final e in store.all('preset').entries)
      if (e.value['form'] == form) Preset.fromJson(e.key, e.value),
  ]..sort((a, b) => a.name.compareTo(b.name));

  void savePreset(Preset x) => _put('preset', x.id, x.toJson());

  void deletePreset(String id) {
    store.delete('preset', id);
    notifyListeners();
  }

  List<Machine> get machines => [
    for (final e in store.all('machine').entries)
      Machine.fromJson(e.key, e.value),
  ]..sort((a, b) => a.name.compareTo(b.name));

  void saveMachine(Machine x) => _put('machine', x.id, x.toJson());

  void deleteMachine(String id) {
    store.delete('machine', id);
    notifyListeners();
  }

  /// Newest first.
  List<Note> get notes =>
      [for (final e in store.all('note').entries) Note.fromJson(e.key, e.value)]
        ..sort((a, b) => b.date.compareTo(a.date));

  void saveNote(Note x) => _put('note', x.id, x.toJson());

  void deleteNote(Note x) => _deleteWithFile('note', x.id, x.audio);

  /// Where the file attached to the record [id] is kept, beside the photos.
  File? attachment(String id, String extension) {
    final dir = store.photoDir;
    return dir == null || extension.isEmpty
        ? null
        : File('$dir/$id.$extension');
  }

  void _deleteWithFile(String kind, String id, String extension) {
    store.delete(kind, id);
    final file = attachment(id, extension);
    if (file != null && file.existsSync()) file.deleteSync();
    notifyListeners();
  }

  /// Every file which belongs to a record: photos, scans and recordings.
  /// Scans of invoices and receipts kept on this device.
  List<File> get paperFiles => [
    for (final x in papers) ?attachment(x.id, x.file),
  ];

  Map<String, File> get files => {
    for (final x in photos) x.id: ?photoFile(x),
    for (final x in papers) x.id: ?attachment(x.id, x.file),
    for (final x in notes) x.id: ?attachment(x.id, x.audio),
  };

  /// Names from the ministry's list, fetched on this device.
  List<String> get fertiliserRegister {
    final text = store.local('fertilisers');
    return text.isEmpty ? const [] : (jsonDecode(text) as List).cast<String>();
  }

  void saveFertiliserRegister(List<String> names) {
    store.setLocal('fertilisers', jsonEncode(names));
    notifyListeners();
  }

  List<Use> get used => uses(
    treatments: treatments,
    fertilisations: fertilisations,
    otherUses: otherUses,
    treatings: treatings,
    feedings: feedings,
    works: [
      for (final e in store.all('work').entries) Work.fromJson(e.key, e.value),
    ],
    crops: crops,
  );

  /// Replaces all data with a backup made by the app.
  void restore(String path) {
    store.restore(path);
    _loadSettings();
    notifyListeners();
  }

  /// After data arrived from the server.
  void reload() => notifyListeners();

  /// Empties this device; see [Store.wipe].
  void wipe() {
    store.wipe();
    reload();
  }

  /// Newest first.
  List<FieldPhoto> get photos => [
    for (final e in store.all('photo').entries)
      FieldPhoto.fromJson(e.key, e.value),
  ]..sort((a, b) => b.date.compareTo(a.date));

  /// The picture of a photo; it may still be on its way from another device.
  File? photoFile(FieldPhoto x) {
    final dir = store.photoDir;
    return dir == null ? null : File('$dir/${x.fileName}');
  }

  void addPhoto(FieldPhoto x, List<int> bytes) {
    final file = photoFile(x)!;
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes, flush: true);
    savePhoto(x);
  }

  void savePhoto(FieldPhoto x) => _put('photo', x.id, x.toJson());

  void deletePhoto(FieldPhoto x) {
    store.delete('photo', x.id);
    final file = photoFile(x);
    if (file != null && file.existsSync()) file.deleteSync();
    notifyListeners();
  }

  /// What the application of a season says, if one was read.
  ApplicationInfo? applicationOf(int season) {
    final x = store.all('application')['$season'];
    return x == null ? null : ApplicationInfo.fromJson(x);
  }

  void saveApplication(ApplicationInfo x) =>
      _put('application', x.id, x.toJson());

  List<Declaration> get declarations => [
    for (final x in store.all('declaration').values) Declaration.fromJson(x),
  ];

  void deleteDeclaration(Declaration x) {
    store.delete('declaration', x.id);
    notifyListeners();
  }

  void saveDeclaration(Declaration x) => _put('declaration', x.id, x.toJson());

  List<Certificate> get certificates => [
    for (final e in store.all('certificate').entries)
      Certificate.fromJson(e.key, e.value),
  ]..sort((a, b) => a.due.compareTo(b.due));

  void saveCertificate(Certificate x) => _put('certificate', x.id, x.toJson());

  void deleteCertificate(String id) {
    store.delete('certificate', id);
    notifyListeners();
  }

  List<AnimalEvent> get animalEvents => [
    for (final e in store.all('animal_event').entries)
      AnimalEvent.fromJson(e.key, e.value),
  ];

  void saveAnimalEvent(AnimalEvent x) => _put('animal_event', x.id, x.toJson());

  void deleteAnimalEvent(String id) {
    store.delete('animal_event', id);
    notifyListeners();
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
    notifyListeners();
    try {
      final next = Schedule.after(old, await fetchCalls(), today);
      schedule = next;
      if (store.callsFile case final path?) next.save(File(path));
    } catch (e) {
      scheduleError = '$e';
    }
    scheduleBusy = false;
    notifyListeners();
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
      notifyListeners();
    }
  }

  List<Building> get buildings => [
    for (final e in store.all('building').entries)
      Building.fromJson(e.key, e.value),
  ]..sort((a, b) => a.name.compareTo(b.name));

  void saveBuilding(Building b) => _put('building', b.id, b.toJson());

  /// Its animals are left without a place.
  void deleteBuilding(String id) {
    for (final a in animals) {
      if (a.building == id) saveAnimal(a.at('', ''));
    }
    store.delete('building', id);
    notifyListeners();
  }

  /// The animals with a card, and the cattle of the register without one.
  /// Cattle are known by their ear tag.
  List<Animal> get animals {
    final events = animalEvents;
    final ids = {for (final e in events) e.id};
    final present = cattlePresent(events);
    final out = <String, Animal>{
      for (final e in present.entries)
        e.key: Animal(
          id: e.key,
          tag: e.key,
          kind: e.value.kind == AnimalKind.birth
              ? HerdKind.calf
              : e.value.female == false
              ? HerdKind.bull
              : HerdKind.cow,
          female: e.value.female,
          owner: e.value.owner,
          born: e.value.kind == AnimalKind.birth ? e.value.date : null,
        ),
    };
    for (final e in store.all('animal').entries) {
      var a = Animal.fromJson(e.key, e.value);
      // an event deleted in the register takes the departure back
      if (a.goneEvent.isNotEmpty && !ids.contains(a.goneEvent)) {
        a = a.change({'gone_event': ''});
      }
      // sold or dead in the register, without the card knowing
      if (a.goneEvent.isEmpty &&
          a.kind.species == Species.cattle &&
          !present.containsKey(a.id)) {
        final left = events
            .where((x) => x.tag == a.id && x.kind.removes)
            .firstOrNull;
        if (left != null) a = a.change({'gone_event': left.id});
      }
      out[e.key] = a;
    }
    return out.values.toList()..sort((a, b) => a.tag.compareTo(b.tag));
  }

  void saveAnimal(Animal a) => _put('animal', a.id, a.toJson());

  /// The name of another herd's owner; empty for our own animals.
  String ownerName(String id) =>
      presets('herd_owner').where((o) => o.id == id).firstOrNull?.name ?? '';

  /// Why [a] cannot stand on [place] of [b], as a key of the text; null when
  /// it can.
  String? moveProblem(Animal a, Building b, String place) {
    if (a.kind.species != b.species) return 'herd.move.species';
    if (!b.places.contains(place)) return 'moves.gone';
    if (a.kind.group && !place.startsWith('p')) return 'herd.move.group';
    final there = animals
        .where(
          (x) =>
              x.id != a.id &&
              x.goneEvent.isEmpty &&
              x.building == b.id &&
              x.place == place,
        )
        .fold(0, (sum, x) => sum + x.count);
    return there + a.count > b.capacity(place) ? 'herd.move.full' : null;
  }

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
    notifyListeners();
  }

  void deleteAnimal(String id) {
    store.delete('animal', id);
    notifyListeners();
  }

  /// [count] heads leave the farm by [event]; a part of a group stays.
  void removeAnimal(Animal a, AnimalEvent event) {
    saveAnimalEvent(
      AnimalEvent.fromJson(event.id, {...event.toJson(), 'owner': a.owner}),
    );
    if (a.kind.group && event.count < a.count) {
      saveAnimal(a.change({'count': a.count - event.count}));
      saveAnimal(
        Animal.fromJson(Store.newId(), {
          ...a.toJson(),
          'count': event.count,
          'gone_event': event.id,
        }),
      );
    } else {
      saveAnimal(a.change({'gone_event': event.id}));
    }
  }

  /// Takes a departure back; the place may be taken meanwhile.
  void returnAnimal(Animal a) {
    final building = buildings.where((b) => b.id == a.building).firstOrNull;
    final there = animals
        .where(
          (x) =>
              x.goneEvent.isEmpty &&
              x.building == a.building &&
              x.place == a.place,
        )
        .fold(0, (sum, x) => sum + x.count);
    final fits =
        building != null &&
        a.place.isNotEmpty &&
        there + a.count <= building.capacity(a.place);
    saveAnimal(a.change({'gone_event': '', if (!fits) 'place': ''}));
    deleteAnimalEvent(a.goneEvent);
  }

  /// Newest first.
  List<Treating> get treatings => [
    for (final e in store.all('vet_treatment').entries)
      Treating.fromJson(e.key, e.value),
  ]..sort((a, b) => b.date.compareTo(a.date));

  void saveTreating(Treating x) => _put('vet_treatment', x.id, x.toJson());

  void deleteTreating(String id) {
    store.delete('vet_treatment', id);
    notifyListeners();
  }

  HerdDays herdDays(Species s) =>
      HerdDays.of(s, store.all('herd_rule')[s.name] ?? const {});

  /// Keeps what differs from the typical days.
  void saveHerdDays(Species s, HerdDays days) {
    final typical = HerdDays.typical(s).toJson();
    final changed = {
      for (final e in days.toJson().entries)
        if (e.value > 0 && e.value != typical[e.key]) e.key: e.value,
    };
    // an empty rule is stored too, so that a reset reaches the other devices
    _put('herd_rule', s.name, {
      for (final key in typical.keys) key: changed[key] ?? 0,
    });
  }

  /// Newest first.
  List<Feeding> get feedings => [
    for (final e in store.all('feeding').entries)
      Feeding.fromJson(e.key, e.value),
  ]..sort((a, b) => b.date.compareTo(a.date));

  void saveFeeding(Feeding x) => _put('feeding', x.id, x.toJson());

  void deleteFeeding(String id) {
    store.delete('feeding', id);
    notifyListeners();
  }

  /// Names of what of [category] has been bought or counted.
  List<String> stockNames(Category category) => {
    for (final p in papers)
      for (final l in p.lines)
        if (l.category == category) l.name,
  }.toList()..sort();

  /// Heats, births and further doses, as dates to be reminded of.
  List<Deadline> get herdDates {
    final here = [
      for (final a in animals)
        if (a.goneEvent.isEmpty) a,
    ];
    final until = addDays(today, 395);
    String label(Animal a) => a.name.isNotEmpty ? a.name : a.tag;
    final byId = {for (final a in here) a.id: a};
    return [
      for (final a in here)
        for (final e in breedingPlan(a, today, herdDays(a.kind.species)))
          if (!e.date.isAfter(until))
            Deadline(e.date, 'due.herd_${e.what}', {'name': label(a)}),
      for (final x in treatings)
        if (byId[x.animal] case final a?)
          for (var i = 1; i < x.days; i++)
            if (!addDays(x.date, i).isBefore(today))
              Deadline(addDays(x.date, i), 'due.dose', {
                'name': label(a),
                'drug': x.drug.isEmpty ? x.what : x.drug,
              }),
    ];
  }

  /// A photo for a scheme ticked as sent is no longer asked for.
  bool _photoDone(Deadline d) =>
      d.key == 'due.manure_photo' &&
      doneDuties.contains(
        'photo-${d.date.toIso8601String().substring(0, 10)}-${d.args['parcels']}',
      );

  List<Deadline> get dueDates => [
    ..._recordDates.where((d) => !_photoDone(d)),
    ...herdDates,
    ..._machineDates,
    ..._paymentDates,
    ...dutyDates,
  ]..sort((a, b) => a.date.compareTo(b.date));

  /// Unpaid purchases, for those who see the money.
  List<Deadline> get _paymentDates => [
    if (seesMoney)
      for (final p in papers)
        if (p.payBy case final day?)
          Deadline(day, 'due.pay', {
            'name': p.party.isEmpty ? p.number : p.party,
          }),
  ];

  List<Deadline> get _machineDates {
    final from = today.subtract(const Duration(days: 60));
    final to = DateTime(today.year, today.month + 13, today.day);
    return [
      for (final m in machines)
        for (final (date, key) in [
          (m.inspection, 'due.inspection'),
          (m.insurance, 'due.insurance'),
          (m.service, 'due.service'),
        ])
          if (date != null && !date.isBefore(from) && !date.isAfter(to))
            Deadline(date, key, {'name': m.name}),
    ];
  }

  List<Deadline> get _recordDates => deadlines(
    today: today,
    parcels: {for (final p in allParcels) p.id: p.number},
    declarations: declarations,
    certificates: certificates,
    soilTests: soilTests,
    fertilisations: fertilisations,
    calls: schedule?.calls ?? const [],
    animals: animalEvents,
    harvests: [
      for (final c in crops)
        if (c.endKind == EndKind.harvest)
          if (c.endedOn case final day?)
            for (final part in c.parts)
              if (allParcels.where((p) => p.id == part.parcelId).firstOrNull
                  case final parcel?)
                (parcel: parcel.number, season: c.season, date: day),
    ],
  );

  /// What the phone should remind of: the dates above and, for every growing
  /// crop, the day its pre-harvest interval ends.
  List<Reminder> get reminders {
    final sprayed = treatments;
    return rem.reminders(
      now: _clock(),
      settings: notify,
      dates: [
        ...dueDates,
        for (final c in crops.where((c) => !c.ended))
          if (harvestAllowedFrom(
                sprayed.where((x) => idsOf(c.id).contains(x.cropId)),
              )
              case final from?)
            Deadline(from, 'due.harvest', {
              'name': [
                c.plotLabel,
                c.name,
              ].where((s) => s.isNotEmpty).join(' '),
            }),
      ],
    );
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
    notifyListeners();
  }

  /// Finished crops are history; anything done on a crop is part of the records.
  /// Drops a crop which has become a part of another one. Its records stay and
  /// are reached through [Crop.origin]; planned works go.
  void removeMerged(Crop c) {
    for (final w in worksOf(c.id)) {
      if (!w.done) store.delete('work', w.id);
    }
    store.delete('crop', c.id);
    notifyListeners();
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
    notifyListeners();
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
    'sprayWidth': sprayWidth,
    'notify': notify.toJson(),
  };

  void _put(String kind, String id, Map<String, Object?> data) {
    store.put(kind, id, data);
    notifyListeners();
  }
}
