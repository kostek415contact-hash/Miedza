import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/core/store.dart';
import '../../domain/records/field_work.dart';
import '../../domain/fields/soil.dart';
import '../../l10n/strings.dart';
import '../common/widgets.dart';
import '../common/stage.dart';
import '../guide/tour.dart';

void _open(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

/// What the numbers of a test mean, one line each.
List<String> soilReading(SoilTest x) {
  final ph = positive(x.ph), p = positive(x.p2o5);
  final k = positive(x.k2o), mg = positive(x.mg);
  String line(String name, String value, SoilClass c) =>
      '$name $value: ${t('soil.class.${c.name}')}';
  return [
    if (ph != null)
      [
        'pH ${x.ph}: ${t('soil.lime.${limeNeed(ph, x.category).name}')}',
        if (limeDose(ph, x.category) > 0)
          '${formatAmount(limeDose(ph, x.category))} t CaO/ha',
      ].join(', '),
    if (p != null) line('P2O5', x.p2o5, phosphorusClass(p)),
    if (k != null) line('K2O', x.k2o, potassiumClass(k, x.category)),
    if (mg != null) line('Mg', x.mg, magnesiumClass(mg, x.category)),
  ];
}

class SoilPage extends StatelessWidget {
  const SoilPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final numbers = {for (final p in farm.allParcels) p.id: p.number};
      final tests = [
        for (final x in farm.soilTests)
          if (numbers.containsKey(x.parcelId)) x,
      ];
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('soil.title')),
        ),
        body: PageBody(
          children: [
            if (farm.can('soil_test'))
              TourMark(
                'soil.add',
                child: FilledButton(
                  onPressed: () => _open(context, SoilForm(farm: farm)),
                  child: Text(t('soil.add')),
                ),
              ),
            gap,
            if (tests.isEmpty)
              Text(t('soil.empty'), textAlign: TextAlign.center),
            for (final x in tests)
              _marked(
                x == tests.first,
                Card(
                  child: ListTile(
                    title: Text(
                      '${t('parcel.title', {'number': numbers[x.parcelId]!})} · '
                      '${formatDate(x.date)}',
                    ),
                    subtitle: Text(
                      [
                        t('soil.category.${x.category.name}'),
                        ...soilReading(x),
                        if (x.old(farm.today)) t('soil.old'),
                      ].join('\n'),
                    ),
                    onTap: () => _open(context, SoilForm(farm: farm, test: x)),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

Widget _marked(bool first, Widget card) =>
    first ? TourMark('soil.list', child: card) : card;

class SoilForm extends StatefulWidget {
  const SoilForm({super.key, required this.farm, this.test});

  final Farm farm;
  final SoilTest? test;

  @override
  State<SoilForm> createState() => _SoilFormState();
}

class _SoilFormState extends State<SoilForm> {
  final _form = GlobalKey<FormState>();
  late final old = widget.test;
  late String? _parcel = old?.parcelId;
  late DateTime _date = old?.date ?? widget.farm.today;
  late SoilCategory _category = old?.category ?? SoilCategory.medium;
  late final _ph = TextEditingController(text: old?.ph);
  late final _p = TextEditingController(text: old?.p2o5);
  late final _k = TextEditingController(text: old?.k2o);
  late final _mg = TextEditingController(text: old?.mg);

  @override
  void dispose() {
    for (final c in [_ph, _p, _k, _mg]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    widget.farm.saveSoilTest(
      SoilTest(
        id: old?.id ?? Store.newId(),
        parcelId: _parcel!,
        date: _date,
        category: _category,
        ph: _ph.text.trim(),
        p2o5: _p.text.trim(),
        k2o: _k.text.trim(),
        mg: _mg.text.trim(),
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final yes = await confirm(
      context,
      t('action.delete'),
      t('soil.confirm_delete'),
      t('action.delete'),
    );
    if (!yes || !mounted) return;
    widget.farm.deleteSoilTest(old!.id);
    Navigator.pop(context);
  }

  Widget _number(TextEditingController c, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: c,
      keyboardType: decimalKeyboard,
      inputFormatters: decimalInput,
      decoration: InputDecoration(labelText: t(label)),
      validator: (v) => v!.trim().isEmpty || positive(v) != null
          ? null
          : t('check.dose_value'),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const FormFooter(),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t('soil.add')),
    ),
    body: Form(
      key: _form,
      child: PageBody(
        children: [
          DropdownButtonFormField<String>(
            initialValue: _parcel,
            isExpanded: true,
            decoration: InputDecoration(labelText: t('log.parcel')),
            items: [
              for (final p in widget.farm.parcels)
                DropdownMenuItem(value: p.id, child: Text(p.number)),
            ],
            onChanged: (v) => _parcel = v,
            validator: (v) => v == null ? t('error.required') : null,
          ),
          gap,
          DateField(
            label: t('soil.date'),
            value: _date,
            clearable: false,
            onChanged: (d) => setState(() => _date = d!),
          ),
          gap,
          DropdownButtonFormField<SoilCategory>(
            initialValue: _category,
            isExpanded: true,
            decoration: InputDecoration(labelText: t('soil.category')),
            items: [
              for (final c in SoilCategory.values)
                DropdownMenuItem(
                  value: c,
                  child: Text(t('soil.category.${c.name}')),
                ),
            ],
            onChanged: (v) => _category = v!,
          ),
          gap,
          _number(_ph, 'soil.ph'),
          _number(_p, 'soil.p2o5'),
          _number(_k, 'soil.k2o'),
          _number(_mg, 'soil.mg'),
          if (widget.farm.can('soil_test'))
            FilledButton(onPressed: _save, child: Text(t('action.save'))),
          if (old != null) ...[
            gap,
            if (widget.farm.mayRemove('soil_test'))
              OutlinedButton(
                onPressed: _delete,
                child: Text(t('action.delete')),
              ),
          ],
        ],
      ),
    ),
  );
}
