import '../../domain/office/deadlines.dart';
import '../../domain/office/duties.dart';
import '../../domain/records/preset.dart';
import '../../domain/office/business.dart';
import 'farm.dart';

/// An insurance policy. [kind] is `crops`, `oc` or `building`.
typedef Policy = ({
  String id,
  String kind,
  String name,
  DateTime until,
  int area,
});

/// Duties and money kept as presets, so that they are synchronised like the
/// rest without new kinds of records.
extension Duties on Farm {
  Map<String, Object?> get dutySettings =>
      presets('duties').firstOrNull?.data ?? const {};

  void setDuty(String key, Object? value) => savePreset(
    Preset(
      id: 'duties-settings',
      form: 'duties',
      name: 'settings',
      data: {...dutySettings, key: value},
    ),
  );

  bool get lowDrift => dutySettings['low_drift'] as bool? ?? false;
  bool get paysKrus => dutySettings['krus'] as bool? ?? true;
  bool get paysTax => dutySettings['tax'] as bool? ?? true;
  double get exciseRateSet =>
      (dutySettings['rate'] as num?)?.toDouble() ?? exciseRate;

  /// Hectares of agricultural land: as typed, or of the parcels.
  double get farmland =>
      (dutySettings['ha'] as num?)?.toDouble() ??
      parcels.fold(0, (sum, p) => sum + p.usable) / 100;

  /// Cattle, sheep and goats in livestock units.
  double get grazingUnits =>
      (dutySettings['djp'] as num?)?.toDouble() ??
      animals
          .where((a) => a.goneEvent.isEmpty && a.kind.species.name != 'pigs')
          .fold(0, (sum, a) => sum + livestockUnit(a.kind) * a.count);

  double get allUnits =>
      grazingUnits +
      animals
          .where((a) => a.goneEvent.isEmpty && a.kind.species.name == 'pigs')
          .fold(0, (sum, a) => sum + livestockUnit(a.kind) * a.count);

  double get pigCount =>
      (dutySettings['pigs'] as num?)?.toDouble() ??
      animals
          .where((a) => a.goneEvent.isEmpty && a.kind.species.name == 'pigs')
          .fold(0, (sum, a) => sum + a.count);

  Set<String> get doneDuties => {for (final p in presets('done')) p.name};

  void setDone(String key, bool done) => done
      ? savePreset(
          Preset(id: 'done-$key', form: 'done', name: key, data: const {}),
        )
      : deletePreset('done-$key');

  /// Litres of diesel on the invoices and receipts of a period.
  double fuelBought(DateTime from, DateTime to) => papers
      .where((p) => !p.sale && p.kind != PaperKind.count)
      .where((p) => !p.date.isBefore(from) && !p.date.isAfter(to))
      .expand((p) => p.lines)
      .where((l) => l.category == Category.fuel)
      .fold(0, (sum, l) {
        final base = toBase(l.quantity, l.unit);
        return sum + (base != null && base.$2 == 'l' ? base.$1 : 0);
      });

  List<Policy> get policies => [
    for (final p in presets('policy'))
      (
        id: p.id,
        kind: p.data['kind'] as String? ?? 'crops',
        name: p.name,
        until: DateTime.parse(p.data['until'] as String),
        area: p.data['area'] as int? ?? 0,
      ),
  ]..sort((a, b) => a.until.compareTo(b.until));

  void savePolicy(Policy p) => savePreset(
    Preset(
      id: p.id,
      form: 'policy',
      name: p.name,
      data: {
        'kind': p.kind,
        'until': p.until.toIso8601String().substring(0, 10),
        'area': p.area,
      },
    ),
  );

  /// Ares insured by the crop policies still running, and ares of crops.
  (int, int) get insured => (
    policies
        .where((p) => p.kind == 'crops' && !p.until.isBefore(today))
        .fold(0, (sum, p) => sum + p.area),
    crops
        .where((c) => c.season == season && c.kind.name == 'main' && !c.ended)
        .fold(0, (sum, c) => sum + c.area),
  );

  /// Three months after the last trial of a backup; before the first one the
  /// start of the next quarter.
  DateTime get backupCheckDue {
    final last = DateTime.tryParse(store.local('backup_checked'));
    return last != null
        ? DateTime(last.year, last.month + 3, last.day)
        : DateTime(today.year, (today.month - 1) ~/ 3 * 3 + 4);
  }

  /// Payments not ticked off, applications for the refund and ends of
  /// policies; money is shown only to those who see it.
  List<Deadline> get dutyDates {
    if (parcels.isEmpty) return const [];
    final day = DateTime(today.year, today.month, today.day);
    final from = DateTime(day.year, day.month, day.day - 60);
    final to = DateTime(day.year, day.month + 13, day.day);
    final done = doneDuties;
    final out = [
      if (seesMoney) ...[
        for (final year in [day.year - 1, day.year, day.year + 1])
          for (final p in payments(year, krus: paysKrus, tax: paysTax))
            // an old payment is not worth nagging about once a new one is due
            if (!done.contains(p.id) && !p.date.isBefore(day))
              Deadline(p.date, 'due.${p.key}', {'number': p.number}),
        for (final year in [day.year, day.year + 1])
          for (final round in [1, 2])
            if (exciseRound(year, round) case final r
                when !done.contains('excise-$year-$round')) ...[
              Deadline(r.opens, 'due.excise_open', const {}),
              Deadline(r.closes, 'due.excise_end', const {}),
            ],
        for (final p in policies)
          Deadline(p.until, 'due.policy', {'name': p.name}),
        for (final p in papers)
          if (p.sale && p.payBy != null && !done.contains('paid-${p.id}'))
            Deadline(p.payBy!, 'due.buyer', {'name': p.party}),
      ],
      // a backup which was never tried may not work
      Deadline(backupCheckDue, 'due.backup', const {}),
      // game damage is best reported within three days of seeing it
      for (final s in spots)
        if (s.kind == 'game' && !done.contains('damage-${s.id}'))
          Deadline(
            DateTime(s.date.year, s.date.month, s.date.day + 3),
            'due.damage',
            const {},
          ),
      if (crops.any((c) => c.season == day.year && !c.ended)) ...[
        Deadline(DateTime(day.year, 10, 20), 'due.n_mineral', const {}),
        Deadline(DateTime(day.year, 10, 31), 'due.n_solid', const {}),
      ],
    ];
    return [
      for (final d in out)
        if (!d.date.isBefore(from) && d.date.isBefore(to)) d,
    ];
  }
}

/// A point noted in a field, or damage to be reported. [kind] is `stone`,
/// `wet`, `weeds`, `boar`, `other`, or for damage `game` and `weather`.
typedef Spot = ({
  String id,
  String kind,
  DateTime date,
  String parcelId,
  int area,
  double? lat,
  double? lon,
  String note,
});

const spotKinds = ['stone', 'wet', 'shade', 'weeds', 'boar', 'other'];
const damageKinds = ['game', 'weather'];

extension Spots on Farm {
  List<Spot> get spots => [
    for (final p in presets('spot'))
      (
        id: p.id,
        kind: p.data['kind'] as String? ?? 'other',
        date: DateTime.parse(p.data['date'] as String),
        parcelId: p.data['parcel'] as String? ?? '',
        area: p.data['area'] as int? ?? 0,
        lat: (p.data['lat'] as num?)?.toDouble(),
        lon: (p.data['lon'] as num?)?.toDouble(),
        note: p.data['note'] as String? ?? '',
      ),
  ]..sort((a, b) => b.date.compareTo(a.date));

  void saveSpot(Spot s) => savePreset(
    Preset(
      id: s.id,
      form: 'spot',
      name: s.id,
      data: {
        'kind': s.kind,
        'date': s.date.toIso8601String().substring(0, 10),
        'parcel': s.parcelId,
        'area': s.area,
        'lat': s.lat,
        'lon': s.lon,
        'note': s.note,
      },
    ),
  );
}
