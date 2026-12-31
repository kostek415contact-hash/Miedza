import 'package:material_ui/material_ui.dart';

import '../../data/imports/label_text.dart';
import '../../domain/records/label_limits.dart';
import '../../domain/records/mix.dart';
import '../../domain/records/register.dart';
import '../../l10n/strings.dart';

/// Looks up the pre-harvest interval on the label and shows what it found.
class PreHarvestNote extends StatefulWidget {
  const PreHarvestNote({
    super.key,
    required this.product,
    required this.crop,
    required this.onDays,
    required this.onLimits,
  });

  final RegisterProduct product;
  final String crop;
  final ValueChanged<int> onDays;
  final ValueChanged<LabelLimits> onLimits;

  @override
  State<PreHarvestNote> createState() => _PreHarvestNoteState();
}

class _PreHarvestNoteState extends State<PreHarvestNote> {
  String _text = t('harvest.reading');

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    String text;
    int? days;
    LabelLimits? limits;
    try {
      final info = await readLabel(widget.product, widget.crop);
      limits = info?.limits;
      final found = info?.harvest;
      days = found?.days;
      text = found == null
          ? t('harvest.none')
          : t(days == null ? 'harvest.check' : 'harvest.found', {
              'days': days ?? '',
              'text': found.excerpt,
            });
    } catch (_) {
      text = t('harvest.failed');
    }
    if (!mounted) return;
    if (days != null) widget.onDays(days);
    if (limits != null) {
      widget.onLimits(limits);
      text = '$text\n${_describe(limits)}';
    }
    setState(() => _text = text);
  }

  String _describe(LabelLimits l) {
    if (l.isEmpty) return t('limits.none');
    return [
      t('limits.title', {'crop': widget.crop}),
      if (l.maxDose case final dose?)
        t('limits.dose', {'dose': formatNumber(dose), 'unit': l.doseUnit}),
      if (l.maxCount case final count?) t('limits.count', {'count': count}),
      if (l.intervalDays case final days?) t('limits.interval', {'days': days}),
      if (l.waterFrom case final from?)
        t('limits.water', {
          'water': from == l.waterTo ? '$from' : '$from–${l.waterTo}',
        }),
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(_text, style: Theme.of(context).textTheme.bodySmall),
  );
}
