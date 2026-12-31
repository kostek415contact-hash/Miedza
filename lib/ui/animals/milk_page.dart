import 'package:material_ui/material_ui.dart';

import '../common/kit.dart';
import '../../data/core/duties.dart';
import '../../data/core/farm.dart';
import '../../data/core/husbandry.dart';
import '../../domain/animals/animals.dart';
import '../../domain/animals/herd.dart';
import '../../l10n/strings.dart';
import 'herd_plan.dart';
import '../common/widgets.dart';
import '../common/stage.dart';
import '../common/mock.dart';
import '../common/farm_icons.dart';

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
  String? _error;
  final _values = <String, TextEditingController>{};
  late var _date = farm.today;

  @override
  void dispose() {
    for (final c in _values.values) {
      c.dispose();
    }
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

  TextEditingController _of(Animal a) =>
      _values[a.id] ??= TextEditingController();

  /// The guide points at the first animal only.
  Widget _marked(int i, Widget card) =>
      i == 0 ? TourMark('milk.value', child: card) : card;

  /// Every filled field is one reading.
  void _save() {
    final filled = [
      for (final a in _here)
        if (_of(a).text.trim().isNotEmpty) a,
    ];
    final wrong = filled.any((a) => (_parse(_of(a).text) ?? 0) <= 0);
    setState(() => _error = filled.isEmpty || wrong ? 'milk.bad_value' : null);
    if (_error != null) return;
    for (final a in filled) {
      farm.saveReading(
        _milk ? 'milk' : 'weigh',
        a.id,
        _date,
        _parse(_of(a).text)!,
      );
      _of(a).clear();
    }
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
      final here = _here;
      return Scaffold(
        bottomNavigationBar: FormFooter(
          label: farm.can('preset') && here.isNotEmpty
              ? t(_milk ? 'milk.save' : 'milk.save_weight')
              : null,
          onPressed: _save,
        ),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('milk.title')),
          actions: [TourButton('milk', farm: farm)],
        ),
        body: PageBody(
          maxWidth: 1100,
          children: split(
            context,
            [
              TourMark(
                'milk.kind',
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final milk in [true, false])
                      ChoiceChip(
                        label: Text(t(milk ? 'milk.milk' : 'milk.weight')),
                        selected: _milk == milk,
                        onSelected: (_) => setState(() {
                          _milk = milk;
                          _error = null;
                          for (final c in _values.values) {
                            c.clear();
                          }
                        }),
                      ),
                  ],
                ),
              ),
              gap,
              TourMark(
                'milk.date',
                child: DateField(
                  label: t('animal.date'),
                  value: _date,
                  clearable: false,
                  onChanged: (d) => setState(() => _date = d!),
                ),
              ),
              gap,
              if (here.isEmpty) Text(t('milk.nobody')),
              for (final (i, a) in here.indexed) ...[
                _marked(
                  i,
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                      child: Row(
                        spacing: 12,
                        children: [
                          FarmIcon(kindIcon(a.kind), size: 30),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  animalLabel(a),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  [
                                    if (a.tag.isNotEmpty) a.tag,
                                    if (all
                                            .where((r) => r.animal == a.id)
                                            .lastOrNull
                                        case final r?)
                                      t('milk.last', {
                                        'value': _one(r.value),
                                        'date': formatDate(r.date),
                                      }),
                                  ].join(' · '),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 110,
                            child: TextField(
                              key: ValueKey('${_milk}_${a.id}'),
                              controller: _of(a),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 20),
                              keyboardType: decimalKeyboard,
                              inputFormatters: decimalInput,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                suffixText: _milk ? 'l' : 'kg',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_milk)
                  if (farm.withdrawalUntil(a.id, _date, milk: true)
                      case final until?)
                    InfoCard(
                      warn: true,
                      leading: const Icon(Icons.warning_amber),
                      title: t('milk.withdrawn', {'date': formatDate(until)}),
                    ),
                gap,
              ],
              if (_error case final e?)
                Text(
                  t(e),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
            [
              if (rows.isEmpty)
                InfoCard(
                  leading: const Icon(Icons.bar_chart, size: 30),
                  title: t('milk.none_yet'),
                  sub: t(_milk ? 'milk.none_milk' : 'milk.none_weight'),
                ),
              if (rows.isNotEmpty)
                InfoCard(
                  title: t(_milk ? 'milk.mean' : 'milk.mean_weight', {
                    'value': _milk ? _one(mean) : mean.toStringAsFixed(2),
                  }),
                  sub: all.isEmpty
                      ? null
                      : t('milk.last_day', {'date': formatDate(all.last.date)}),
                ),
              for (final (a, v, of) in rows)
                InfoCard(
                  title: _label(a),
                  warn: rows.length > 2 && v < mean * 0.7,
                  sub: [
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
                  trailing: _milk
                      ? '${_one(v)} l'
                      : '${v.toStringAsFixed(2)} kg/d',
                ),
              if (_milk && farm.seesMoney && farm.can('preset'))
                Fold(
                  title: t('milk.money'),
                  children: [
                    _money('milk_price', 'milk.price'),
                    gap,
                    _money('feed_day', 'milk.feed'),
                  ],
                ),
              Text(
                t(_milk ? 'milk.note' : 'milk.note_weight'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    },
  );
}
