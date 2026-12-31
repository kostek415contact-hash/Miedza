import 'package:material_ui/material_ui.dart';

import '../data/duties.dart';
import '../data/farm.dart';
import '../data/husbandry.dart';
import '../domain/animals.dart';
import '../domain/herd.dart';
import '../l10n/strings.dart';
import 'herd_plan.dart';
import 'widgets.dart';
import 'stage.dart';

String _one(double v) => v.toStringAsFixed(1).replaceAll('.', ',');
double? _parse(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

/// Milk and weights, the weakest first.
class MilkPage extends StatefulWidget {
  const MilkPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<MilkPage> createState() => _MilkState();
}

class _MilkState extends State<MilkPage> {
  Farm get farm => widget.farm;

  var _milk = true;
  String? _animal, _error;
  final _who = TextEditingController();
  final _value = TextEditingController();
  late var _date = farm.today;

  @override
  void dispose() {
    _who.dispose();
    _value.dispose();
    super.dispose();
  }

  List<Animal> get _here => [
    for (final a in farm.animals)
      if (a.goneEvent.isEmpty && (!_milk || a.kind.species != Species.pigs)) a,
  ];

  String _label(Animal a) => [
    if (a.name.isNotEmpty) a.name,
    if (a.tag.isNotEmpty) a.tag,
    if (a.name.isEmpty && a.tag.isEmpty) animalLabel(a),
  ].join(' ');

  void _save() {
    final typed = _who.text.trim().toLowerCase();
    final found = [
      for (final a in _here)
        if (typed.isNotEmpty && _label(a).toLowerCase().contains(typed)) a,
    ];
    // the last digits of a tag are enough when they name one animal
    final animal =
        found.where((a) => _label(a).toLowerCase() == typed).firstOrNull ??
        (found.length == 1 ? found.single : null);
    final value = _parse(_value.text);
    setState(
      () => _error = animal == null
          ? 'milk.who_unclear'
          : value == null || value <= 0
          ? 'milk.bad_value'
          : null,
    );
    if (_error != null) return;
    farm.saveReading(_milk ? 'milk' : 'weigh', animal!.id, _date, value!);
    _animal = animal.id;
    _who.clear();
    _value.clear();
  }

  Widget _money(String key, String label) => TextFormField(
    initialValue: '${farm.dutySettings[key] ?? ''}'.replaceAll('.', ','),
    keyboardType: decimalKeyboard,
    inputFormatters: decimalInput,
    decoration: InputDecoration(labelText: t(label)),
    onChanged: (v) => farm.setDuty(key, _parse(v)),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final form = _milk ? 'milk' : 'weigh';
      final all = farm.readings(form);
      final price = farm.seesMoney
          ? (farm.dutySettings['milk_price'] as num?)?.toDouble()
          : null;
      final feed = (farm.dutySettings['feed_day'] as num?)?.toDouble();
      final rows = <(Animal, double, List<AnimalReading>)>[];
      for (final a in _here) {
        final of = [
          for (final r in all)
            if (r.animal == a.id) r,
        ];
        final v = _milk ? averageMilk(of, farm.today) : dailyGain(of);
        if (v != null) rows.add((a, v, of));
      }
      rows.sort((a, b) => a.$2.compareTo(b.$2));
      final mean = rows.isEmpty
          ? 0.0
          : rows.fold(0.0, (s, r) => s + r.$2) / rows.length;
      final last = all.where((r) => r.animal == _animal).lastOrNull;
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('milk.title')),
        ),
        body: PageBody(
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final milk in [true, false])
                  ChoiceChip(
                    label: Text(t(milk ? 'milk.milk' : 'milk.weight')),
                    selected: _milk == milk,
                    onSelected: (_) => setState(() => _milk = milk),
                  ),
              ],
            ),
            gap,
            SuggestField(
              controller: _who,
              label: t('milk.who'),
              options: [for (final a in _here) _label(a)],
              onChanged: (_) {
                final a = _here
                    .where((a) => _label(a) == _who.text)
                    .firstOrNull;
                if (a != null) setState(() => _animal = a.id);
              },
            ),
            gap,
            TextField(
              controller: _value,
              keyboardType: decimalKeyboard,
              inputFormatters: decimalInput,
              decoration: InputDecoration(
                labelText: t(_milk ? 'milk.litres' : 'milk.kg'),
                helperText: last == null
                    ? null
                    : t('milk.last', {
                        'value': _one(last.value),
                        'date': formatDate(last.date),
                      }),
              ),
              onSubmitted: (_) => _save(),
            ),
            gap,
            DateField(
              label: t('animal.date'),
              value: _date,
              clearable: false,
              onChanged: (d) => setState(() => _date = d!),
            ),
            if (_error case final e?)
              Text(
                t(e),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (_milk && _animal != null)
              if (farm.withdrawalUntil(_animal!, _date, milk: true)
                  case final until?)
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber),
                    title: Text(
                      t('milk.withdrawn', {'date': formatDate(until)}),
                    ),
                  ),
                ),
            gap,
            if (farm.can('preset'))
              FilledButton(onPressed: _save, child: Text(t('action.save'))),
            gap,
            if (_milk && farm.seesMoney && farm.can('preset')) ...[
              _money('milk_price', 'milk.price'),
              gap,
              _money('feed_day', 'milk.feed'),
              gap,
            ],
            for (final (a, v, of) in rows)
              Card(
                child: ListTile(
                  title: Text(_label(a)),
                  subtitle: Text(
                    [
                      if (_milk && price != null && feed != null)
                        t('milk.margin', {
                          'money': (v * price - feed)
                              .toStringAsFixed(2)
                              .replaceAll('.', ','),
                        }),
                      if (_milk && price != null && feed != null)
                        if (v * price < feed) t('milk.losing'),
                      if (rows.length > 2 && v < mean * 0.7) t('milk.weak'),
                      if (!_milk) t('milk.now', {'value': _one(of.last.value)}),
                    ].join(' · '),
                  ),
                  trailing: Text(
                    _milk ? '${_one(v)} l' : '${v.toStringAsFixed(2)} kg/d',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
            Text(
              t(_milk ? 'milk.note' : 'milk.note_weight'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      );
    },
  );
}
