part of 'farm.dart';

/// The records of the fields and the office: what is read and saved.
extension FarmRecords on Farm {
  /// Newest first.
  List<OtherUse> get otherUses => _records(
    'other_use',
    OtherUse.fromJson,
    (a, b) => b.date.compareTo(a.date),
  );

  void saveOtherUse(OtherUse x) => _put('other_use', x.id, x.toJson());

  void deleteOtherUse(String id) {
    store.delete('other_use', id);
    _changed();
  }

  /// Newest first.
  List<SoilTest> get soilTests => _records(
    'soil_test',
    SoilTest.fromJson,
    (a, b) => b.date.compareTo(a.date),
  );

  void saveSoilTest(SoilTest x) => _put('soil_test', x.id, x.toJson());

  void deleteSoilTest(String id) {
    store.delete('soil_test', id);
    _changed();
  }

  /// Plans by crop id.
  Map<String, FertPlan> get fertPlans => {
    for (final e in store.all('fert_plan').entries)
      e.key: FertPlan.fromJson(e.value),
  };

  void saveFertPlan(String cropId, FertPlan plan) =>
      _put('fert_plan', cropId, plan.toJson());

  /// Newest first.
  List<Fertilisation> get fertilisations => _records(
    'fertilisation',
    Fertilisation.fromJson,
    (a, b) => b.date.compareTo(a.date),
  );

  void saveFertilisation(Fertilisation f) =>
      _put('fertilisation', f.id, f.toJson());

  void deleteFertilisation(String id) {
    store.delete('fertilisation', id);
    _changed();
  }

  /// Every field work, oldest first.
  List<Work> get works =>
      _records('work', Work.fromJson, (a, b) => a.date.compareTo(b.date));

  List<Work> worksOf(String cropId) => List.of(
    _byCrop<Work>('work', () => works, (w) => w.cropId)[cropId] ?? const [],
  );

  void saveWork(Work w) => _put('work', w.id, w.toJson());

  void deleteWork(String id) {
    store.delete('work', id);
    _changed();
  }

  /// Invoices, receipts and stock counts, newest first.
  List<Paper> get papers =>
      _records('document', Paper.fromJson, (a, b) => b.date.compareTo(a.date));

  void savePaper(Paper x) => _put('document', x.id, x.toJson());

  void deletePaper(Paper x) => _deleteWithFile('document', x.id, x.file);

  /// Saved sets of one form, by name.
  List<Preset> presets(String form) => [
    for (final p in _records(
      'preset',
      Preset.fromJson,
      (a, b) => a.name.compareTo(b.name),
    ))
      if (p.form == form) p,
  ];

  void savePreset(Preset x) => _put('preset', x.id, x.toJson());

  void deletePreset(String id) {
    store.delete('preset', id);
    _changed();
  }

  List<Machine> get machines =>
      _records('machine', Machine.fromJson, (a, b) => a.name.compareTo(b.name));

  void saveMachine(Machine x) => _put('machine', x.id, x.toJson());

  void deleteMachine(String id) {
    store.delete('machine', id);
    _changed();
  }

  /// Newest first.
  List<Note> get notes =>
      _records('note', Note.fromJson, (a, b) => b.date.compareTo(a.date));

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
    _changed();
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
    _changed();
  }

  List<Use> get used => uses(
    treatments: treatments,
    fertilisations: fertilisations,
    otherUses: otherUses,
    treatings: treatings,
    feedings: feedings,
    works: works,
    crops: crops,
  );

  /// Newest first.
  List<FieldPhoto> get photos => _records(
    'photo',
    FieldPhoto.fromJson,
    (a, b) => b.date.compareTo(a.date),
  );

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
    _changed();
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
    _changed();
  }

  void saveDeclaration(Declaration x) => _put('declaration', x.id, x.toJson());

  List<Certificate> get certificates => _records(
    'certificate',
    Certificate.fromJson,
    (a, b) => a.due.compareTo(b.due),
  );

  void saveCertificate(Certificate x) => _put('certificate', x.id, x.toJson());

  void deleteCertificate(String id) {
    store.delete('certificate', id);
    _changed();
  }
}
