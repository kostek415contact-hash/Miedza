import 'package:material_ui/material_ui.dart';

import '../data/label_text.dart';
import '../domain/pre_harvest.dart';
import '../domain/register.dart';
import '../l10n/strings.dart';

/// Looks up the pre-harvest interval on the label and shows what it found.
class PreHarvestNote extends StatefulWidget {
  const PreHarvestNote({
    super.key,
    required this.product,
    required this.crop,
    required this.onDays,
  });

  final RegisterProduct product;
  final String crop;
  final ValueChanged<int> onDays;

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
    try {
      final PreHarvest? found = await readPreHarvest(
        widget.product,
        widget.crop,
      );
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
    setState(() => _text = text);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(_text, style: Theme.of(context).textTheme.bodySmall),
  );
}
