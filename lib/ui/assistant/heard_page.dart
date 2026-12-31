import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/registers/register_asset.dart';
import '../../data/core/store.dart';
import '../../domain/assistant/command.dart';
import '../../domain/records/fertiliser_catalog.dart';
import '../../domain/records/field_work.dart';
import '../../domain/records/hints.dart';
import '../../domain/fields/models.dart';
import '../../domain/records/treatment.dart';
import '../../l10n/strings.dart';
import '../fields/end_crop_page.dart';
import '../records/fertilisation_form.dart';
import '../common/hint_boxes.dart';
import 'said.dart';
import '../common/stage.dart';
import '../records/treatment_form.dart';
import '../common/widgets.dart';
import '../records/work_pages.dart';

/// "Did I get it right?": what was understood from a sentence about a field
/// work, to correct before it goes further. A plain work is saved from here;
/// a spraying, fertilising, sowing or harvest needs more than a sentence says,
/// so it goes on to its form, filled in.
class HeardPage extends StatefulWidget {
  const HeardPage({
    super.key,
    required this.farm,
    required this.choice,
    required this.sentence,
    this.cropId,
    this.date,
    this.amount,
    this.product,
  });

  /// Read beforehand, in place of what the sentence alone would give.
  final String? cropId, amount, product;
  final DateTime? date;

  final Farm farm;

  /// 'spray', 'fertilisation' or a [WorkKind].
  final Object choice;
  final String sentence;

  @override
  State<HeardPage> createState() => _HeardPageState();
}

class _HeardPageState extends State<HeardPage> {
  final _form = GlobalKey<FormState>();
  late final farm = widget.farm;
  late final List<Crop> _crops = [
    for (final c in farm.crops)
      if (c.season == farm.season && !c.ended) c,
  ];
  late String? _cropId = () {
    if (_crops.any((c) => c.id == widget.cropId)) return widget.cropId;
    final named = mentioned(widget.sentence, _crops, (c) => c.name);
    if (named.length == 1) return named.single.id;
    return _crops.length == 1 ? _crops.single.id : null;
  }();
  late DateTime _date =
      widget.date ??
      dayOf(widget.sentence, farm.today, dayWords()) ??
      farm.today;
  late final _amount = TextEditingController(
    text: widget.amount ?? amountOf(widget.sentence, t('say.units').split(',')),
  );
  late final String? _product = widget.product ?? _findProduct();

  bool get _spray => widget.choice == 'spray';
  bool get _fertiliser => widget.choice == 'fertilisation';
  bool get _harvest => widget.choice == WorkKind.harvest;

  /// Saved right here, without a form.
  bool get _direct =>
      widget.choice is WorkKind &&
      widget.choice != WorkKind.sowing &&
      !_harvest;

  String get _what => switch (widget.choice) {
    final WorkKind k => t('work.kind.${k.name}'),
    _ => t('work.${widget.choice}'),
  };

  /// A name said in the sentence, when only one fits: of those used before,
  /// and for fertilisers also of the catalogue.
  String? _findProduct() {
    String? only(Iterable<String> names) {
      final found = mentioned(widget.sentence, names.toSet(), (n) => n);
      return found.length == 1 ? found.single : null;
    }

    if (_spray) {
      return only(farm.treatments.expand((x) => x.products).map((p) => p.name));
    }
    if (_fertiliser) {
      final used = farm.fertilisations.map((f) => f.name).toList();
      return mentioned(widget.sentence, used, (n) => n).isNotEmpty
          ? only(used)
          : only(fertiliserCatalog.map(catalogName));
    }
    return null;
  }

  /// Machine, depth and worker of the last work of this kind.
  Work? get _last {
    final earlier = [
      for (final c in farm.crops)
        for (final x in farm.worksOf(c.id))
          if (x.kind == widget.choice) x,
    ]..sort((a, b) => b.date.compareTo(a.date));
    return earlier.firstOrNull;
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _accept() {
    if (!_form.currentState!.validate()) return;
    final crop = _crops.firstWhere((c) => c.id == _cropId);
    final amount = _amount.text.trim();
    if (_direct) {
      final kind = widget.choice as WorkKind;
      final last = _last;
      final id = Store.newId();
      farm.saveWork(
        Work(
          id: id,
          cropId: crop.id,
          kind: kind,
          date: _date,
          done: !_date.isAfter(farm.today),
          machine: last?.machine ?? '',
          depth: last?.depth ?? '',
          worker: last?.worker ?? '',
        ),
      );
      showSaved(
        context,
        title: '$_what · ${crop.name}',
        lines: [savedWhen(_date, crop.area)],
        undo: farm.mayRemove('work') ? () => farm.deleteWork(id) : null,
      );
      return;
    }
    Widget next() {
      if (_spray) {
        final last = farm.treatments
            .expand((x) => x.products)
            .where((p) => p.name == _product)
            .firstOrNull;
        return TreatmentForm(
          farm: farm,
          cropId: crop.id,
          date: _date,
          product: _product == null && amount.isEmpty
              ? null
              : UsedProduct(
                  name: _product ?? '',
                  permitNo:
                      last?.permitNo ??
                      register.products
                          .where((p) => p.name == _product)
                          .firstOrNull
                          ?.permitNo ??
                      '',
                  dose: amount.isEmpty ? last?.dose ?? '' : amount,
                  unit: last?.unit ?? 'l/ha',
                  preHarvestDays: last?.preHarvestDays,
                ),
        );
      }
      if (_fertiliser) {
        return FertilisationForm(
          farm: farm,
          cropId: crop.id,
          date: _date,
          name: _product,
          dose: amount.isEmpty ? null : amount,
        );
      }
      if (_harvest) {
        return EndCropPage(
          farm: farm,
          crop: crop,
          date: _date,
          total: amount.isEmpty ? null : amount,
        );
      }
      return WorkForm(
        farm: farm,
        cropId: crop.id,
        kind: widget.choice as WorkKind,
        date: _date,
      );
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(builder: (_) => next()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final crop = _crops.where((c) => c.id == _cropId).firstOrNull;
    final dose = positive(_amount.text);
    final last = _direct ? _last : null;
    final with_ = [
      if (last?.machine.isNotEmpty ?? false) last!.machine,
      if (last?.depth.isNotEmpty ?? false) '${last!.depth} cm',
      if (last?.worker.isNotEmpty ?? false) last!.worker,
    ].join(' · ');
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('heard.title')),
      ),
      bottomNavigationBar: FormFooter(
        label: t(_direct ? 'heard.save' : 'heard.next'),
        onPressed: _accept,
      ),
      body: Form(
        key: _form,
        child: PageBody(
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _what,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text('„${widget.sentence.trim()}”'),
                  ],
                ),
              ),
            ),
            Text(t('heard.hint')),
            gap,
            CropPick(
              label: t('treatment.crop'),
              crops: _crops,
              selected: _cropId,
              name: (c) => '${c.name} · ${formatHectares(c.area)} ha',
              onPick: (id) => setState(() => _cropId = id),
            ),
            gap,
            DateField(
              label: t('work.date'),
              value: _date,
              clearable: false,
              onChanged: (d) => setState(() => _date = d!),
            ),
            gap,
            if (_spray || _fertiliser) ...[
              if (_product != null) ...[
                Text(_product, style: Theme.of(context).textTheme.titleMedium),
                gap,
              ],
              NumberStep(
                controller: _amount,
                label: t('heard.dose'),
                onChanged: () => setState(() {}),
              ),
              if (crop != null && dose != null)
                Text(
                  t('heard.total', {
                    'total': formatAmount(dose * crop.area / 100),
                  }),
                ),
              gap,
            ],
            if (_harvest) ...[
              NumberStep(controller: _amount, label: t('end.total')),
              gap,
            ],
            if (with_.isNotEmpty) ...[Text(with_), gap],
            if (crop != null)
              HintBoxes(
                farm: farm,
                operation: switch (widget.choice) {
                  final WorkKind k => workOperation(k),
                  'spray' => sprayOperation,
                  _ => fertiliserOperation,
                },
                crops: [crop],
                date: _date,
              ),
          ],
        ),
      ),
    );
  }
}
