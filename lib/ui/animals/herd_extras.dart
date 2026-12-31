import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/core/store.dart';
import '../../domain/animals/animals.dart';
import '../../domain/office/business.dart';
import '../../domain/records/field_work.dart';
import '../../domain/animals/herd.dart';
import '../../l10n/strings.dart';
import '../money/documents_page.dart';
import '../common/widgets.dart';
import '../common/stage.dart';
import '../common/kit.dart';

/// The farm's own numbers of days of breeding, per species.
class HerdDaysPage extends StatefulWidget {
  const HerdDaysPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<HerdDaysPage> createState() => _HerdDaysPageState();
}

class _HerdDaysPageState extends State<HerdDaysPage> {
  Species _species = Species.cattle;
  final _fields = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    _show(_species);
  }

  void _show(Species s) {
    final days = widget.farm.herdDays(s).toJson();
    for (final e in days.entries) {
      (_fields[e.key] ??= TextEditingController()).text = '${e.value}';
    }
    _species = s;
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    widget.farm.saveHerdDays(
      _species,
      HerdDays.fromJson({
        for (final e in _fields.entries)
          e.key: int.tryParse(e.value.text.trim()) ?? 0,
      }),
    );
    setState(() => _show(_species));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t('herd.days.saved'))));
  }

  @override
  Widget build(BuildContext context) {
    final typical = HerdDays.typical(_species).toJson();
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('herd.days.title')),
      ),
      body: PageBody(
        children: [
          SpeciesPicker(
            value: _species,
            onChanged: (s) => setState(() => _show(s)),
          ),
          gap,
          Text(t('herd.days.about')),
          gap,
          for (final e in typical.entries)
            if (e.value > 0) ...[
              TextField(
                controller: _fields[e.key],
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: t('herd.days.${e.key}'),
                  helperText: t('herd.days.typical', {'days': e.value}),
                ),
              ),
              gap,
            ],
          if (widget.farm.can('herd_rule'))
            FilledButton(onPressed: _save, child: Text(t('action.save'))),
        ],
      ),
    );
  }
}

/// Cattle, pigs, sheep or goats.
class SpeciesPicker extends StatelessWidget {
  const SpeciesPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final Species value;
  final ValueChanged<Species> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final s in Species.values)
        ChoiceChip(
          label: Text(t('animal.${s.name}')),
          selected: value == s,
          onSelected: (_) => onChanged(s),
        ),
    ],
  );
}

/// Feed taken from the warehouse.
class FeedingPage extends StatefulWidget {
  const FeedingPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<FeedingPage> createState() => _FeedingPageState();
}

class _FeedingPageState extends State<FeedingPage> {
  final _name = TextEditingController();
  final _quantity = TextEditingController();
  late DateTime _date = widget.farm.today;
  String _unit = 'kg';

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    super.dispose();
  }

  void _save() {
    final quantity = positive(_quantity.text);
    if (_name.text.trim().isEmpty || quantity == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('feed.needed'))));
      return;
    }
    widget.farm.saveFeeding(
      Feeding(
        id: Store.newId(),
        date: _date,
        name: _name.text.trim(),
        quantity: quantity,
        unit: _unit,
      ),
    );
    setState(_quantity.clear);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.farm,
    builder: (context, _) => Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('feed.title')),
      ),
      body: PageBody(
        children: [
          Explain(children: [Text(t('feed.about'))]),
          gap,
          SuggestField(
            controller: _name,
            label: t('feed.name'),
            options: widget.farm.stockNames(Category.feed),
          ),
          gap,
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: TextField(
                  controller: _quantity,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(labelText: t('feed.quantity')),
                ),
              ),
              DropdownButton<String>(
                value: _unit,
                items: [
                  for (final u in ['kg', 't', 'l', 'pcs'])
                    DropdownMenuItem(value: u, child: Text(t('unit.$u'))),
                ],
                onChanged: (v) => setState(() => _unit = v!),
              ),
            ],
          ),
          gap,
          DateField(
            label: t('animal.date'),
            value: _date,
            clearable: false,
            onChanged: (d) => setState(() => _date = d!),
          ),
          gap,
          if (widget.farm.can('feeding'))
            FilledButton(onPressed: _save, child: Text(t('feed.add'))),
          gap,
          for (final f in widget.farm.feedings)
            Card(
              child: ListTile(
                title: Text(f.name),
                subtitle: Text(
                  '${formatDate(f.date)} · '
                  '${formatQuantity(f.quantity)} ${t('unit.${f.unit}')}',
                ),
                trailing: !widget.farm.mayRemove('feeding')
                    ? null
                    : IconButton(
                        tooltip: t('action.delete'),
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final yes = await confirm(
                            context,
                            t('action.delete'),
                            t('feed.delete'),
                            t('action.delete'),
                          );
                          if (yes) widget.farm.deleteFeeding(f.id);
                        },
                      ),
              ),
            ),
        ],
      ),
    ),
  );
}
