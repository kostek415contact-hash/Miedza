part of 'farm.dart';

/// Buildings, animals and what is done with them.
extension FarmHerd on Farm {
  List<AnimalEvent> get animalEvents =>
      _records('animal_event', AnimalEvent.fromJson);

  void saveAnimalEvent(AnimalEvent x) => _put('animal_event', x.id, x.toJson());

  void deleteAnimalEvent(String id) {
    store.delete('animal_event', id);
    _changed();
  }

  List<Building> get buildings => _records(
    'building',
    Building.fromJson,
    (a, b) => a.name.compareTo(b.name),
  );

  void saveBuilding(Building b) => _put('building', b.id, b.toJson());

  /// Its animals are left without a place.
  void deleteBuilding(String id) {
    for (final a in animals) {
      if (a.building == id) saveAnimal(a.at('', ''));
    }
    store.delete('building', id);
    _changed();
  }

  /// The animals with a card, and the cattle of the register without one.
  /// Cattle are known by their ear tag.
  List<Animal> get animals {
    final cards = store.all('animal'), register = store.all('animal_event');
    final made = _animals;
    if (made != null &&
        identical(made.$1, cards) &&
        identical(made.$2, register)) {
      return List.of(made.$3);
    }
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
    for (final e in cards.entries) {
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
    final list = out.values.toList()..sort((a, b) => a.tag.compareTo(b.tag));
    _animals = (cards, register, list);
    return List.of(list);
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

  void deleteAnimal(String id) {
    store.delete('animal', id);
    _changed();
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
  List<Treating> get treatings => _records(
    'vet_treatment',
    Treating.fromJson,
    (a, b) => b.date.compareTo(a.date),
  );

  void saveTreating(Treating x) => _put('vet_treatment', x.id, x.toJson());

  void deleteTreating(String id) {
    store.delete('vet_treatment', id);
    _changed();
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
  List<Feeding> get feedings =>
      _records('feeding', Feeding.fromJson, (a, b) => b.date.compareTo(a.date));

  void saveFeeding(Feeding x) => _put('feeding', x.id, x.toJson());

  void deleteFeeding(String id) {
    store.delete('feeding', id);
    _changed();
  }

  /// Names of what of [category] has been bought or counted.
  List<String> stockNames(Category category) => {
    for (final p in papers)
      for (final l in p.lines)
        if (l.category == category) l.name,
  }.toList()..sort();
}
