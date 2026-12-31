import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/autofill.dart';
import '../domain/accounts.dart';
import '../domain/business.dart';
import '../domain/feed.dart';
import '../domain/herd.dart';
import '../domain/models.dart';
import '../domain/preset.dart';
import '../l10n/strings.dart';
import 'rotation_page.dart';
import 'widgets.dart';
import 'stage.dart';
import 'kit.dart';

const _recipe = 'feed_recipe', _value = 'feed_value', _ration = 'ration';

double? _number(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

String _plain(num? v) => v == null || v == 0
    ? ''
    : (v % 1 == 0 ? '${v.round()}' : '$v').replaceAll('.', ',');

/// The feed in the warehouse by name, in kilograms and złoty per kilogram.
Map<String, ({double? kg, double? price})> _feedStock(Farm farm) {
  final out = <String, ({double? kg, double? price})>{};
  for (final s in warehouse(farm.papers, farm.used)) {
    if (s.key.category != Category.feed || s.key.unit != 'kg') continue;
    out[s.name.toLowerCase()] = (kg: s.quantity, price: s.price);
  }
  return out;
}

List<FeedRecipe> _recipes(Farm farm) => [
  for (final p in farm.presets(_recipe))
    FeedRecipe.fromData(p.id, p.name, p.data),
];

/// Mixes, what they cost and how long the stock lasts, and the fodder the herd
/// needs in a year.
class FeedMixPage extends StatelessWidget {
  const FeedMixPage({super.key, required this.farm});

  final Farm farm;

  void _open(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final stock = _feedStock(farm);
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('feedmix.title')),
        ),
        body: PageBody(
          children: [
            Explain(children: [Text(t('feedmix.about'))]),
            gap,
            for (final r in _recipes(farm))
              Card(
                child: ListTile(
                  title: Text(r.name),
                  subtitle: Text(
                    [
                      if (r.group.isNotEmpty) r.group,
                      for (final p in r.parts)
                        '${p.name} ${_plain(p.percent)}%',
                      if (daysLeft(r, (n) => stock[n.toLowerCase()]?.kg)
                          case final left?)
                        t('feedmix.lasts', {
                          'days': left.days,
                          'name': left.first,
                        }),
                    ].join(' · '),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      _open(context, MixBatchPage(farm: farm, id: r.id)),
                ),
              ),
            if (farm.can('preset'))
              FilledButton.icon(
                icon: const Icon(Icons.add),
                label: Text(t('feedmix.new')),
                onPressed: () => _open(context, MixForm(farm: farm)),
              ),
            gap,
            OutlinedButton(
              onPressed: () => _open(context, MixValuesPage(farm: farm)),
              child: Text(t('feedmix.values')),
            ),
            gap,
            OutlinedButton(
              onPressed: () => _open(context, FodderPage(farm: farm)),
              child: Text(t('feedmix.demand')),
            ),
          ],
        ),
      );
    },
  );
}

typedef _PartRow = ({
  TextEditingController name,
  TextEditingController percent,
});

/// A recipe being written or changed.
class MixForm extends StatefulWidget {
  const MixForm({super.key, required this.farm, this.recipe});

  final Farm farm;
  final FeedRecipe? recipe;

  @override
  State<MixForm> createState() => _MixFormState();
}

class _MixFormState extends State<MixForm> {
  late final _name = TextEditingController(text: widget.recipe?.name);
  late final _group = TextEditingController(text: widget.recipe?.group);
  late final _mixer = TextEditingController(
    text: _plain(widget.recipe?.mixerKg),
  );
  late final _daily = TextEditingController(
    text: _plain(widget.recipe?.dailyKg),
  );
  late final _parts = <_PartRow>[
    for (final p in widget.recipe?.parts ?? const <FeedPart>[])
      _row(p.name, _plain(p.percent)),
    if (widget.recipe == null) ...[_row(), _row()],
  ];

  static _PartRow _row([String name = '', String percent = '']) => (
    name: TextEditingController(text: name),
    percent: TextEditingController(text: percent),
  );

  @override
  void dispose() {
    for (final c in [_name, _group, _mixer, _daily]) {
      c.dispose();
    }
    for (final r in _parts) {
      r.name.dispose();
      r.percent.dispose();
    }
    super.dispose();
  }

  List<FeedPart> get _filled => [
    for (final r in _parts)
      if (r.name.text.trim().isNotEmpty)
        if (_number(r.percent.text) case final percent? when percent > 0)
          (name: r.name.text.trim(), percent: percent),
  ];

  void _save() {
    if (_name.text.trim().isEmpty || _filled.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('feedmix.needed'))));
      return;
    }
    final recipe = FeedRecipe(
      id: widget.recipe?.id ?? Store.newId(),
      name: _name.text.trim(),
      group: _group.text.trim(),
      mixerKg: _number(_mixer.text) ?? 0,
      dailyKg: _number(_daily.text) ?? 0,
      parts: _filled,
    );
    widget.farm.savePreset(
      Preset(
        id: recipe.id,
        form: _recipe,
        name: recipe.name,
        data: recipe.toData(),
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final names = widget.farm.stockNames(Category.feed);
    final sum = _filled.fold(0.0, (s, p) => s + p.percent);
    TextField number(TextEditingController c, String label, String suffix) =>
        TextField(
          controller: c,
          keyboardType: decimalKeyboard,
          inputFormatters: decimalInput,
          decoration: InputDecoration(labelText: t(label), suffixText: suffix),
          onChanged: (_) => setState(() {}),
        );
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('feedmix.new')),
      ),
      body: PageBody(
        children: [
          TextField(
            controller: _name,
            decoration: InputDecoration(labelText: t('feedmix.name')),
          ),
          gap,
          SuggestField(
            controller: _group,
            label: t('feedmix.group'),
            options: suggestions(_recipes(widget.farm).map((r) => r.group)),
          ),
          gap,
          for (final (i, r) in _parts.indexed) ...[
            Row(
              key: ObjectKey(r.name),
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Expanded(
                  child: SuggestField(
                    controller: r.name,
                    label: t('feedmix.ingredient'),
                    options: names,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                SizedBox(
                  width: 90,
                  child: number(r.percent, 'feedmix.share', '%'),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: t('action.delete'),
                  onPressed: () => setState(() => _parts.removeAt(i)),
                ),
              ],
            ),
            gap,
          ],
          TextButton.icon(
            icon: const Icon(Icons.add),
            label: Text(t('feedmix.add_part')),
            onPressed: () => setState(() => _parts.add(_row())),
          ),
          Text(
            t('feedmix.sum', {
              'value': _plain(sum).isEmpty ? '0' : _plain(sum),
            }),
          ),
          gap,
          number(_mixer, 'feedmix.mixer', 'kg'),
          gap,
          number(_daily, 'feedmix.daily', 'kg'),
          gap,
          FilledButton(onPressed: _save, child: Text(t('action.save'))),
        ],
      ),
    );
  }
}

/// One recipe made: how much of everything, load by load.
class MixBatchPage extends StatefulWidget {
  const MixBatchPage({super.key, required this.farm, required this.id});

  final Farm farm;
  final String id;

  @override
  State<MixBatchPage> createState() => _MixBatchState();
}

class _MixBatchState extends State<MixBatchPage> {
  final _amount = TextEditingController();

  Farm get farm => widget.farm;

  @override
  void initState() {
    super.initState();
    final r = _recipes(farm).where((r) => r.id == widget.id).firstOrNull;
    _amount.text = _plain(
      r == null ? 0 : (r.mixerKg > 0 ? r.mixerKg : r.dailyKg),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _done(FeedRecipe r, double kg) async {
    final yes = await confirm(
      context,
      t('feedmix.done'),
      t('feedmix.done_ask', {'kg': _plain(kg)}),
      t('feedmix.done'),
    );
    if (!yes || !mounted) return;
    for (final (name, part) in weigh(r, kg)) {
      farm.saveFeeding(
        Feeding(
          id: Store.newId(),
          date: farm.today,
          name: name,
          quantity: (part * 10).round() / 10,
          unit: 'kg',
        ),
      );
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t('feedmix.booked'))));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final r = _recipes(farm).where((r) => r.id == widget.id).firstOrNull;
      if (r == null) return const Scaffold();
      final kg = _number(_amount.text) ?? 0;
      final stock = _feedStock(farm);
      final values = {
        for (final p in farm.presets(_value)) p.name.toLowerCase(): p.data,
      };
      final price = blend(r, (n) => stock[n.toLowerCase()]?.price);
      final protein = blend(
        r,
        (n) => (values[n.toLowerCase()]?['protein'] as num?)?.toDouble(),
      );
      final energy = blend(
        r,
        (n) => (values[n.toLowerCase()]?['energy'] as num?)?.toDouble(),
      );
      final all = loads(kg, r.mixerKg);
      final full = all.where((l) => l == r.mixerKg).length;
      final theme = Theme.of(context);
      Widget list(String title, double load) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              for (final (name, part) in weigh(r, load))
                Row(
                  children: [
                    Expanded(child: Text(name)),
                    Text(
                      '${part.toStringAsFixed(part < 10 ? 1 : 0).replaceAll('.', ',')} kg',
                      style: theme.textTheme.titleMedium,
                    ),
                  ],
                ),
            ],
          ),
        ),
      );
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(r.name),
          actions: [
            if (farm.can('preset'))
              IconButton(
                icon: const Icon(Icons.edit),
                tooltip: t('feedmix.edit'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MixForm(farm: farm, recipe: r),
                  ),
                ),
              ),
            if (farm.mayRemove('preset'))
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: t('action.delete'),
                onPressed: () async {
                  final yes = await confirm(
                    context,
                    t('action.delete'),
                    t('feedmix.delete', {'name': r.name}),
                    t('action.delete'),
                  );
                  if (!yes || !context.mounted) return;
                  Navigator.pop(context);
                  farm.deletePreset(r.id);
                },
              ),
          ],
        ),
        body: PageBody(
          children: [
            TextField(
              controller: _amount,
              keyboardType: decimalKeyboard,
              inputFormatters: decimalInput,
              decoration: InputDecoration(
                labelText: t('feedmix.amount'),
                suffixText: 'kg',
              ),
              onChanged: (_) => setState(() {}),
            ),
            gap,
            if (full > 0)
              list(
                t('feedmix.load', {'count': full, 'kg': _plain(r.mixerKg)}),
                r.mixerKg,
              ),
            for (final rest in all.where((l) => l != r.mixerKg))
              list(t('feedmix.load', {'count': 1, 'kg': _plain(rest)}), rest),
            gap,
            if (price != null)
              Text(
                t('feedmix.cost', {
                  'tonne': (price * 1000).round(),
                  'batch': (price * kg).round(),
                }),
              )
            else
              Text(t('feedmix.no_price'), style: theme.textTheme.bodySmall),
            if (protein != null)
              Text(t('feedmix.protein', {'value': protein.toStringAsFixed(1)})),
            if (energy != null)
              Text(t('feedmix.energy', {'value': energy.toStringAsFixed(1)})),
            if (daysLeft(r, (n) => stock[n.toLowerCase()]?.kg) case final left?)
              Text(t('feedmix.lasts', {'days': left.days, 'name': left.first})),
            gap,
            if (farm.can('feeding'))
              FilledButton.icon(
                icon: const Icon(Icons.check),
                label: Text(t('feedmix.done')),
                onPressed: kg > 0 ? () => _done(r, kg) : null,
              ),
          ],
        ),
      );
    },
  );
}

/// Protein and energy of the ingredients, as the farmer has them from an
/// analysis or a label.
class MixValuesPage extends StatelessWidget {
  const MixValuesPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) {
    final names = {
      for (final r in _recipes(farm))
        for (final p in r.parts) p.name,
    }.toList()..sort();
    final saved = {
      for (final p in farm.presets(_value)) p.name.toLowerCase(): p,
    };
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('feedmix.values')),
      ),
      body: PageBody(
        children: [
          Text(
            t(names.isEmpty ? 'feedmix.values_empty' : 'feedmix.values_about'),
          ),
          for (final name in names)
            _ValueRow(farm: farm, name: name, saved: saved[name.toLowerCase()]),
        ],
      ),
    );
  }
}

class _ValueRow extends StatefulWidget {
  const _ValueRow({required this.farm, required this.name, this.saved});

  final Farm farm;
  final String name;
  final Preset? saved;

  @override
  State<_ValueRow> createState() => _ValueRowState();
}

class _ValueRowState extends State<_ValueRow> {
  late final String _id = widget.saved?.id ?? Store.newId();
  late final _data = <String, Object?>{...?widget.saved?.data};

  Widget _field(String key, String label) => Expanded(
    child: TextFormField(
      initialValue: _plain(_data[key] as num?),
      keyboardType: decimalKeyboard,
      inputFormatters: decimalInput,
      decoration: InputDecoration(labelText: t(label)),
      onChanged: (text) {
        _data[key] = _number(text);
        widget.farm.savePreset(
          Preset(id: _id, form: _value, name: widget.name, data: _data),
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.name),
        Row(
          spacing: 8,
          children: [
            _field('protein', 'feedmix.value.protein'),
            _field('energy', 'feedmix.value.energy'),
          ],
        ),
      ],
    ),
  );
}

/// Silage, grain and hay for a year, from the heads of the herd and what one
/// animal gets a day.
class FodderPage extends StatefulWidget {
  const FodderPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<FodderPage> createState() => _FodderState();
}

class _FodderState extends State<FodderPage> {
  Farm get farm => widget.farm;

  late final _saved = {for (final p in farm.presets(_ration)) p.name: p};
  late final _ids = <String, String>{
    for (final e in _saved.entries) e.key: e.value.id,
  };
  late final _daily = <String, Map<String, Object?>>{
    for (final e in _saved.entries) e.key: {...e.value.data},
  };

  Map<String, int> get _heads {
    final out = <String, int>{};
    for (final a in farm.animals) {
      if (a.goneEvent.isNotEmpty) continue;
      out[a.kind.name] = (out[a.kind.name] ?? 0) + a.count;
    }
    return out;
  }

  void _keep(String kind, Fodder f, String text) {
    final data = _daily.putIfAbsent(kind, () => {});
    data[f.name] = _number(text);
    farm.savePreset(
      Preset(
        id: _ids.putIfAbsent(kind, Store.newId),
        form: _ration,
        name: kind,
        data: data,
      ),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final heads = _heads;
    final need = yearlyTonnes(heads, {
      for (final e in _daily.entries)
        e.key: {
          for (final f in Fodder.values)
            if (e.value[f.name] case final num v) f: v.toDouble(),
        },
    });
    Ares planned(String crop) => farm.crops
        .where((c) => c.season == farm.season && cropKey(c.name) == crop)
        .fold<Ares>(0, (s, c) => s + c.parts.fold(0, (a, p) => a + p.area));
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('feedmix.demand')),
      ),
      body: PageBody(
        children: [
          Text(
            t(heads.isEmpty ? 'feedmix.no_animals' : 'feedmix.demand_about'),
          ),
          for (final kind in HerdKind.values)
            if (heads[kind.name] case final count?) ...[
              gap,
              Text('${t('herd.kind.${kind.name}')}: $count'),
              Row(
                spacing: 8,
                children: [
                  for (final f in Fodder.values)
                    Expanded(
                      child: TextFormField(
                        initialValue: _plain(
                          _daily[kind.name]?[f.name] as num?,
                        ),
                        keyboardType: decimalKeyboard,
                        inputFormatters: decimalInput,
                        decoration: InputDecoration(
                          labelText: t('feedmix.fodder.${f.name}'),
                        ),
                        onChanged: (text) => _keep(kind.name, f, text),
                      ),
                    ),
                ],
              ),
            ],
          gap,
          for (final f in Fodder.values)
            if (need[f]! > 0)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  t('feedmix.year', {
                    'fodder': t('feedmix.fodder.${f.name}'),
                    'tonnes': need[f]!.round(),
                  }),
                ),
                subtitle: Text(() {
                  final crop = fodderCrops[f]!;
                  final y = farm.rotationRule('crop:$crop')['yield'] as num?;
                  if (y == null || y <= 0) {
                    return t('feedmix.no_yield', {'crop': t(crop)});
                  }
                  return t('feedmix.hectares', {
                    'crop': t(crop),
                    'need': (need[f]! / y).toStringAsFixed(1),
                    'planned': formatHectares(planned(crop)),
                    'season': farm.season,
                  });
                }()),
              ),
        ],
      ),
    );
  }
}
