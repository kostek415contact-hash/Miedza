import '../fields/models.dart';
import '../records/register.dart';
import '../records/treatment.dart';

double? parseDose(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

/// "630", "6:30" and "6.30" become "06:30". Empty stays empty, anything that is
/// not a time of day gives null.
String? normalizeTime(String text) {
  final s = text.trim();
  if (s.isEmpty) return '';
  final m = RegExp(r'^(\d{1,2})(?:[:.]?(\d{2}))?$').firstMatch(s);
  if (m == null) return null;
  final h = int.parse(m[1]!), min = int.parse(m[2] ?? '0');
  if (h > 23 || min > 59) return null;
  return '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
}

/// The hour and minute of this moment, as typed in the forms.
String timeNow([DateTime? at]) {
  final now = at ?? DateTime.now();
  return normalizeTime('${now.hour}:${now.minute.toString().padLeft(2, '0')}')!;
}

/// Growth stage: empty, one of 00 to 99, or a range such as 31-32.
bool isBbch(String text) =>
    RegExp(r'^(\d{2}(\s*-\s*\d{2})?)?$').hasMatch(text.trim());

/// Something to confirm before a treatment is saved. [key] is a translation
/// key, [args] fill its placeholders.
typedef Warning = ({String key, Map<String, Object> args});

/// Likely mistakes and gaps in [x], compared with the [others] saved before.
List<Warning> treatmentWarnings(
  Treatment x,
  Iterable<Treatment> others, {
  required DateTime today,
  Register? register,
}) {
  final found = <Warning>[];
  void add(String key, [Map<String, Object> args = const {}]) =>
      found.add((key: key, args: args));

  if (x.date.isAfter(today)) add('check.future');
  final rest = others.where((o) => o.id != x.id).toList()
    ..sort((a, b) => b.date.compareTo(a.date));
  for (final p in x.products) {
    final name = p.name.toLowerCase();
    if (rest.any(
      (o) =>
          o.cropId == x.cropId &&
          o.date == x.date &&
          o.products.any((q) => q.name.toLowerCase() == name),
    )) {
      add('check.duplicate', {'name': p.name});
    }
    final last = rest
        .expand((o) => o.products)
        .where((q) => q.name.toLowerCase() == name && q.unit == p.unit)
        .firstOrNull;
    final dose = parseDose(p.dose);
    final before = last == null ? null : parseDose(last.dose);
    if (dose != null &&
        before != null &&
        (dose >= 2 * before || 2 * dose <= before)) {
      add('check.dose', {'name': p.name, 'dose': p.dose, 'last': last!.dose});
    }
    final known = register?.byPermit(p.permitNo) ?? register?.byName(p.name);
    if (register != null && known != null) {
      final until = known.useUntil;
      if (until != null && x.date.isAfter(until)) {
        add('check.expired', {'name': p.name});
      }
      final uses = register.usesFor(x.cropName, product: known);
      if (uses.isEmpty) {
        add('check.crop_not_listed', {'name': p.name});
      } else {
        // the highest maximum among the uses on this crop
        final limits = [
          for (final u in uses)
            if (u.maxDose?.unit == p.unit) u.maxDose!.value,
        ];
        if (dose != null &&
            limits.isNotEmpty &&
            limits.every((max) => dose > max)) {
          add('check.over_max', {'name': p.name, 'dose': p.dose});
        }
      }
    }
    final labelMax = p.labelMaxDose;
    if (dose != null &&
        labelMax != null &&
        p.labelDoseUnit == p.unit &&
        dose > labelMax &&
        !found.any((w) => w.key == 'check.over_max')) {
      add('check.over_label', {'name': p.name, 'dose': p.dose});
    }
    final same = rest.where(
      (o) =>
          o.cropId == x.cropId &&
          o.products.any((q) => q.name.toLowerCase() == name),
    );
    final most = p.maxPerSeason;
    if (most != null && same.length >= most) {
      add('check.too_many', {
        'name': p.name,
        'count': same.length + 1,
        'max': most,
      });
    }
    final interval = p.intervalDays;
    if (interval != null) {
      // hours so that a change of clocks does not shorten a day
      final close = same
          .map((o) => (o.date.difference(x.date).inHours / 24).round().abs())
          .where((days) => days > 0 && days < interval)
          .firstOrNull;
      if (close != null) {
        add('check.too_soon', {'name': p.name, 'days': close, 'min': interval});
      }
    }
    if (p.permitNo.isEmpty) add('check.no_permit', {'name': p.name});
    if (p.preHarvestDays == null) add('check.no_interval', {'name': p.name});
  }
  if (x.eppo.isEmpty) add('check.no_eppo');
  // Dz.U. 2026 poz. 353; 5 m/s only with drift reduction of at least 75 %
  final wind = parseDose(x.wind);
  if (wind != null && wind > 4) add('check.wind', {'wind': x.wind});
  return found;
}

/// EPPO codes are five or six letters and digits; empty is allowed.
bool isEppo(String text) =>
    RegExp(r'^([A-Za-z0-9]{5,6})?$').hasMatch(text.trim());

/// Distinct products used before, the most recent first.
List<UsedProduct> recentProducts(
  Iterable<Treatment> newestFirst, {
  int max = 6,
}) {
  final seen = <String, UsedProduct>{};
  for (final p in newestFirst.expand((x) => x.products)) {
    seen.putIfAbsent(p.name.toLowerCase(), () => p);
  }
  return seen.values.take(max).toList();
}

/// The crop can no longer be sprayed after the day it ended.
bool afterEnd(Crop crop, DateTime date) =>
    crop.endedOn != null && date.isAfter(crop.endedOn!);
