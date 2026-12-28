import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../domain/autofill.dart';
import '../domain/models.dart';
import '../domain/treatment.dart';
import '../l10n/strings.dart';
import 'widgets.dart';

class EndCropPage extends StatefulWidget {
  const EndCropPage({super.key, required this.farm, required this.crop});

  final Farm farm;
  final Crop crop;

  @override
  State<EndCropPage> createState() => _EndCropPageState();
}

class _EndCropPageState extends State<EndCropPage> {
  final _yield = TextEditingController();
  final _residue = TextEditingController();
  EndKind _how = EndKind.harvest;
  late DateTime _date = widget.farm.today;

  @override
  void dispose() {
    _yield.dispose();
    _residue.dispose();
    super.dispose();
  }

  bool get _tooEarly =>
      widget.crop.sownOn != null && _date.isBefore(widget.crop.sownOn!);

  late final DateTime? _harvestFrom = harvestAllowedFrom(
    widget.farm.treatmentsOf(widget.crop.id),
  );

  Future<void> _finish() async {
    final from = _harvestFrom;
    if (_how == EndKind.harvest && from != null && _date.isBefore(from)) {
      final yes = await confirm(
        context,
        t('end.interval_title'),
        t('end.interval_question', {'date': formatDate(from)}),
        t('action.save'),
      );
      if (!yes || !mounted) return;
    }
    widget.farm.saveCrop(
      widget.crop.finish(
        _date,
        _how,
        yieldPerHa: _how == EndKind.harvest ? _yield.text.trim() : '',
        residue: _residue.text.trim(),
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('end.title'))),
    body: PageBody(
      children: [
        Text(
          '${widget.crop.name} · ${formatHectares(widget.crop.area)} ha',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (_harvestFrom != null)
          Text(t('treatment.harvest_from', {'date': formatDate(_harvestFrom)})),
        gap,
        DropdownButtonFormField<EndKind>(
          initialValue: _how,
          decoration: InputDecoration(labelText: t('end.how')),
          items: [
            for (final k in EndKind.values)
              DropdownMenuItem(value: k, child: Text(t('end.${k.name}'))),
          ],
          onChanged: (v) => setState(() => _how = v!),
        ),
        gap,
        DateField(
          label: t('end.date'),
          value: _date,
          clearable: false,
          error: _tooEarly ? t('end.before_sowing') : null,
          onChanged: (d) => setState(() => _date = d!),
        ),
        gap,
        if (_how == EndKind.harvest) ...[
          TextField(
            controller: _yield,
            keyboardType: decimalKeyboard,
            inputFormatters: decimalInput,
            decoration: InputDecoration(labelText: t('end.yield')),
          ),
          gap,
        ],
        SuggestField(
          controller: _residue,
          label: t('end.residue'),
          options: suggestions(widget.farm.crops.map((c) => c.residue)),
        ),
        gap,
        FilledButton(
          onPressed: _tooEarly ? null : _finish,
          child: Text(t('crop.finish')),
        ),
      ],
    ),
  );
}
