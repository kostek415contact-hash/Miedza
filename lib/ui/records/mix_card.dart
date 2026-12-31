import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../domain/records/mix.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';
import '../common/widgets.dart';

/// How much of each product and of spray liquid the treated area needs.
class MixCard extends StatefulWidget {
  const MixCard({
    super.key,
    required this.farm,
    required this.area,
    required this.products,
  });

  final Farm farm;
  final Ares area;
  final List<({String name, double dose, String unit})> products;

  @override
  State<MixCard> createState() => _MixCardState();
}

class _MixCardState extends State<MixCard> {
  late final _water = TextEditingController(text: widget.farm.water);
  late final _tank = TextEditingController(text: widget.farm.tank);

  @override
  void dispose() {
    _water.dispose();
    _tank.dispose();
    super.dispose();
  }

  double _number(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '.')) ?? 0;

  String _amounts(double share) => [
    for (final p in widget.products)
      () {
        final a = productAmount(p.dose * share, p.unit, widget.area);
        return '${p.name}: ${formatNumber(a.value)} ${a.unit}';
      }(),
  ].join('\n');

  Widget _field(TextEditingController controller, String label) => Expanded(
    child: TextField(
      controller: controller,
      keyboardType: decimalKeyboard,
      inputFormatters: decimalInput,
      decoration: InputDecoration(labelText: t(label)),
      onChanged: (_) {
        widget.farm.setSprayer(water: _water.text, tank: _tank.text);
        setState(() {});
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final liquid = _number(_water) * widget.area / 100;
    final tank = _number(_tank);
    final fills = liquid > 0 && tank > 0 ? tankFills(liquid, tank) : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t('mix.title', {'area': formatHectares(widget.area)}),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            gap,
            Text(_amounts(1)),
            Text(
              t('mix.check_label'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            gap,
            Row(
              children: [
                _field(_water, 'mix.water'),
                const SizedBox(width: 8),
                _field(_tank, 'mix.tank'),
              ],
            ),
            if (liquid > 0) ...[
              gap,
              Text(t('mix.liquid', {'litres': formatNumber(liquid)})),
            ],
            if (fills != null && fills.full > 0) ...[
              gap,
              Text(
                t('mix.full', {
                  'count': fills.full,
                  'litres': formatNumber(tank),
                }),
              ),
              Text(_amounts(tank / liquid)),
            ],
            if (fills != null && fills.rest > 0) ...[
              gap,
              Text(t('mix.rest', {'litres': formatNumber(fills.rest)})),
              Text(_amounts(fills.rest / liquid)),
            ],
          ],
        ),
      ),
    );
  }
}
