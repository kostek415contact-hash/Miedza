part of 'treatment_form.dart';

class _Product {
  _Product([UsedProduct? p])
    : name = TextEditingController(text: p?.name),
      permit = TextEditingController(text: p?.permitNo),
      dose = TextEditingController(text: p?.dose),
      days = TextEditingController(text: p?.preHarvestDays?.toString()),
      unit = p?.unit ?? _units.first {
    limits = LabelLimits(
      maxDose: p?.labelMaxDose,
      doseUnit: p?.labelDoseUnit ?? '',
      maxCount: p?.maxPerSeason,
      intervalDays: p?.intervalDays,
    );
  }

  final TextEditingController name, permit, dose, days;
  String unit;

  /// From the label of this product for the chosen crop.
  late LabelLimits limits;

  /// Timing text of the chosen use, shown under the fields.
  String note = '';

  /// The interval filled in from the label, to be dropped when it no longer
  /// applies.
  String? autoDays;

  void forgetAutoDays() {
    if (days.text == autoDays) days.clear();
    autoDays = null;
    limits = const LabelLimits();
  }

  void dispose() {
    for (final c in [name, permit, dose, days]) {
      c.dispose();
    }
  }
}
