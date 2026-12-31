part of 'farm.dart';

/// The dates to be reminded of, gathered from the records.
extension FarmDates on Farm {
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

  List<Deadline> get _recordDates {
    final numbers = {for (final p in allParcels) p.id: p.number};
    return deadlines(
      today: today,
      parcels: numbers,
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
                if (numbers[part.parcelId] case final number?)
                  (parcel: number, season: c.season, date: day),
      ],
    );
  }

  /// What the phone should remind of: the dates above and, for every growing
  /// crop, the day its pre-harvest interval ends.
  List<Reminder> get reminders {
    final sprayed = <String, List<Treatment>>{};
    for (final x in treatments) {
      (sprayed[x.cropId] ??= []).add(x);
    }
    return rem.reminders(
      now: _clock(),
      settings: notify,
      dates: [
        ...dueDates,
        for (final c in crops.where((c) => !c.ended))
          if (harvestAllowedFrom([
                for (final id in {c.id, ...c.origin}) ...?sprayed[id],
              ])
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
}
