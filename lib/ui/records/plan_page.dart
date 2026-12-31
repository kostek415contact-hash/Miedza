import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../domain/fields/crop_catalog.dart';
import '../../domain/records/fert_plan.dart';
import '../../domain/records/field_work.dart';
import '../../domain/fields/models.dart';
import '../../domain/fields/soil.dart';
import '../../l10n/strings.dart';
import '../common/widgets.dart';
import '../common/stage.dart';
import '../common/kit.dart';

/// Applied so far on one crop, kg per hectare of the crop.
({double mineral, double natural, double p2o5, double k2o}) appliedOn(
  Farm farm,
  Crop crop,
) {
  var mineral = 0.0, natural = 0.0, p = 0.0, k = 0.0;
  final ids = farm.idsOf(crop.id);
  for (final f in farm.fertilisations.where((f) => ids.contains(f.cropId))) {
    final share = f.area / crop.area;
    if (f.type.natural) {
      natural += f.nitrogenPerHa * share;
    } else {
      mineral += f.nitrogenPerHa * share;
    }
    p += f.nutrientPerHa(Nutrient.p2o5) * share;
    k += f.nutrientPerHa(Nutrient.k2o) * share;
  }
  return (mineral: mineral, natural: natural, p2o5: p, k2o: k);
}

/// The lightest soil found in the latest tests of the parcels of [crop].
SoilCategory? soilOf(Farm farm, Crop crop) {
  SoilCategory? lightest;
  for (final part in crop.parts) {
    final latest = farm.soilTests
        .where((x) => x.parcelId == part.parcelId)
        .firstOrNull;
    if (latest != null &&
        (lightest == null || latest.category.index < lightest.index)) {
      lightest = latest.category;
    }
  }
  return lightest;
}

/// The nitrogen limit of [crop], when its name is one of the catalogue.
double? nitrogenLimit(Farm farm, Crop crop) {
  final name = crop.name.trim().toLowerCase();
  for (final key in cropCatalog.keys) {
    if (t(key).toLowerCase() == name) {
      return maxNitrogen(key, soilOf(farm, crop));
    }
  }
  return null;
}

bool _isLegume(Crop crop) => legumes.any(
  (key) => t(key).toLowerCase() == crop.name.trim().toLowerCase(),
);

/// Plan against what has been applied, for every crop of the season.
class PlanPage extends StatelessWidget {
  const PlanPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final plans = farm.fertPlans;
      final crops = [
        for (final c in farm.crops)
          if (c.season == farm.season) c,
      ];
      String line(String name, double done, String planned) {
        final plan = positive(planned);
        if (plan == null) return '$name: ${formatAmount(done)} kg/ha';
        return t(done > plan ? 'plan.over' : 'plan.left', {
          'name': name,
          'done': formatAmount(done),
          'plan': formatAmount(plan),
          'rest': formatAmount((done - plan).abs()),
        });
      }

      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('plan.title')),
        ),
        body: PageBody(
          children: [
            Explain(children: [Text(t('plan.note'))]),
            gap,
            if (crops.isEmpty) Text(t('treatment.no_crops')),
            for (final c in crops)
              Builder(
                builder: (context) {
                  final done = appliedOn(farm, c);
                  final plan = plans[c.id] ?? const FertPlan();
                  final limit = nitrogenLimit(farm, c);
                  final planned = positive(plan.n);
                  final over =
                      limit != null &&
                      (done.mineral > limit ||
                          (planned != null && planned > limit));
                  return Card(
                    child: ListTile(
                      title: Text('${c.name} · ${formatHectares(c.area)} ha'),
                      subtitle: Text(
                        [
                          line('N', done.mineral, plan.n),
                          if (done.natural > 0)
                            t('plan.natural', {
                              'kg': formatAmount(done.natural),
                            }),
                          line('P2O5', done.p2o5, plan.p2o5),
                          line('K2O', done.k2o, plan.k2o),
                          if (limit != null)
                            t(
                              _isLegume(c)
                                  ? 'plan.limit_mineral'
                                  : 'plan.limit',
                              {'kg': formatAmount(limit)},
                            ),
                        ].join('\n'),
                      ),
                      trailing: over ? const Icon(Icons.warning_amber) : null,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => PlanForm(farm: farm, crop: c),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      );
    },
  );
}

class PlanForm extends StatefulWidget {
  const PlanForm({super.key, required this.farm, required this.crop});

  final Farm farm;
  final Crop crop;

  @override
  State<PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends State<PlanForm> {
  late final old = widget.farm.fertPlans[widget.crop.id] ?? const FertPlan();
  late final _n = TextEditingController(text: old.n);
  late final _p = TextEditingController(text: old.p2o5);
  late final _k = TextEditingController(text: old.k2o);

  @override
  void dispose() {
    for (final c in [_n, _p, _k]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _number(TextEditingController c, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: c,
      keyboardType: decimalKeyboard,
      inputFormatters: decimalInput,
      decoration: InputDecoration(labelText: t(label)),
      onChanged: (_) => setState(() {}),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final limit = nitrogenLimit(widget.farm, widget.crop);
    final n = positive(_n.text);
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text('${t('plan.title')} · ${widget.crop.name}'),
      ),
      body: PageBody(
        children: [
          _number(_n, 'plan.n'),
          if (limit != null)
            Text(
              t(
                n != null && n > limit
                    ? 'plan.above_limit'
                    : _isLegume(widget.crop)
                    ? 'plan.limit_mineral'
                    : 'plan.limit',
                {'kg': formatAmount(limit)},
              ),
            ),
          gap,
          _number(_p, 'plan.p2o5'),
          _number(_k, 'plan.k2o'),
          if (widget.farm.can('fert_plan'))
            FilledButton(
              onPressed: () {
                widget.farm.saveFertPlan(
                  widget.crop.id,
                  FertPlan(
                    n: _n.text.trim(),
                    p2o5: _p.text.trim(),
                    k2o: _k.text.trim(),
                  ),
                );
                Navigator.pop(context);
              },
              child: Text(t('action.save')),
            ),
        ],
      ),
    );
  }
}
