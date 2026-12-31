import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/maps/land_register.dart';
import '../../data/core/store.dart';
import '../../data/maps/uldk.dart';
import '../../domain/records/autofill.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';
import 'cut_page.dart';
import 'parcel_split_pages.dart';
import '../common/widgets.dart';
import '../common/stage.dart';
import '../common/kit.dart';

class ParcelForm extends StatefulWidget {
  const ParcelForm({
    super.key,
    required this.farm,
    this.parcel,
    this.soil = fetchLandClasses,
  });

  final Farm farm;
  final Parcel? parcel;
  final Future<String> Function(String id, String outline) soil;

  @override
  State<ParcelForm> createState() => _ParcelFormState();
}

class _ParcelFormState extends State<ParcelForm> {
  final _forms = List.generate(3, (_) => GlobalKey<FormState>());

  /// The step shown on a phone while a new parcel is added.
  var _step = 0;
  late final p = widget.parcel;
  late final List<Parcel> _others = widget.farm.parcels;
  late final _number = TextEditingController(text: p?.number);
  late final _area = TextEditingController(
    text: p == null ? '' : formatHectares(p!.area),
  );
  late final _arable = TextEditingController(
    text: (p?.arable ?? 0) > 0 ? formatHectares(p!.arable) : '',
  );
  late final _precinct = TextEditingController(
    text: p?.precinct ?? onlyValue(_others.map((x) => x.precinct)),
  );
  late final _commune = TextEditingController(
    text: p?.commune ?? onlyValue(_others.map((x) => x.commune)),
  );
  late final _cadastral = TextEditingController(text: p?.cadastralId);
  late final _name = TextEditingController(text: p?.name);
  late final _soil = TextEditingController(text: p?.soil);

  @override
  void dispose() {
    for (final c in [
      _number,
      _area,
      _arable,
      _precinct,
      _commune,
      _cadastral,
      _name,
      _soil,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _loading = false;
  late String _outline = p?.outline ?? '';
  late String _outlineId = p?.cadastralId ?? '';
  late NearWater _water = p?.water ?? NearWater.none;
  late bool _slope = p?.slope ?? false;

  void _completeId() {
    _cadastral.text = completeCadastralId(_cadastral.text, _number.text);
  }

  String? _checkId(String value) {
    if (value.isEmpty) return null;
    final id = completeCadastralId(value, _number.text);
    final number = numberFromCadastralId(id);
    if (number == null) return t('parcel.id_incomplete');
    return number == _number.text.trim() ? null : t('parcel.id_mismatch');
  }

  /// Fills the form from the public parcel service, only when asked to.
  Future<void> _fetch() async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) =>
        messenger.showSnackBar(SnackBar(content: Text(text)));
    _completeId();
    final id = _cadastral.text;
    if (numberFromCadastralId(id) == null) {
      say(t('parcel.id_incomplete'));
      return;
    }
    setState(() => _loading = true);
    try {
      final found = await fetchParcel(id);
      if (!mounted) return;
      if (found == null) {
        say(t('uldk.not_found'));
        return;
      }
      _number.text = found.number;
      _precinct.text = found.precinct;
      _commune.text = found.commune;
      // the map works without it, so a failure here is not an error
      try {
        final outline = await fetchOutline(id);
        if (!mounted) return;
        if (outline != null) {
          _outline = outline;
          _outlineId = id;
        }
      } catch (_) {}
      final area = found.mapArea;
      if (area != null) {
        // an area typed by the user stays
        if (_area.text.trim().isEmpty) _area.text = formatHectares(area);
        say(t('uldk.map_area', {'area': formatHectares(area)}));
      }
      // a soil class typed by the user stays
      if (_soil.text.trim().isEmpty && _outlineId == id) {
        await _fetchSoil(quiet: true);
      }
    } catch (_) {
      if (mounted) say(t('uldk.error'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Asks the land register which classes the parcel has.
  Future<void> _fetchSoil({bool quiet = false}) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String key) {
      if (!quiet) messenger.showSnackBar(SnackBar(content: Text(t(key))));
    }

    _completeId();
    final id = _cadastral.text;
    if (numberFromCadastralId(id) == null) {
      say('parcel.id_incomplete');
      return;
    }
    if (!quiet) setState(() => _loading = true);
    try {
      var outline = _outlineId == id ? _outline : '';
      if (outline.isEmpty) outline = await fetchOutline(id) ?? '';
      if (!mounted) return;
      if (outline.isEmpty) {
        say('uldk.not_found');
        return;
      }
      _outline = outline;
      _outlineId = id;
      final soil = await widget.soil(id, outline);
      if (!mounted) return;
      if (soil.isEmpty) {
        say('soil_class.none');
      } else {
        _soil.text = soil;
      }
    } catch (_) {
      say('soil_class.error');
    } finally {
      if (mounted && !quiet) setState(() => _loading = false);
    }
  }

  bool _duplicate() => widget.farm.parcels.any(
    (other) =>
        other.id != p?.id &&
        other.number == _number.text.trim() &&
        other.precinct.toLowerCase() == _precinct.text.trim().toLowerCase(),
  );

  void _save() {
    _completeId();
    if (firstWrongStep(_forms) case final wrong?) {
      setState(() => _step = wrong);
      return;
    }
    widget.farm.saveParcel(
      Parcel(
        id: p?.id ?? Store.newId(),
        number: _number.text.trim(),
        area: parseHectares(_area.text)!,
        precinct: _precinct.text.trim(),
        province: p?.province ?? '',
        county: p?.county ?? '',
        commune: _commune.text.trim(),
        cadastralId: _cadastral.text.trim(),
        name: _name.text.trim(),
        water: _water,
        slope: _slope,
        soil: _soil.text.trim(),
        arable: _cadastral.text.trim() == (p?.cadastralId ?? '')
            ? parseHectares(_arable.text) ?? 0
            : 0,
        classMap: _cadastral.text.trim() == (p?.cadastralId ?? '')
            ? p?.classMap ?? ''
            : '',
        eligible: _cadastral.text.trim() == (p?.cadastralId ?? '')
            ? p?.eligible ?? ''
            : '',
        excluded: _cadastral.text.trim() == (p?.cadastralId ?? '')
            ? p?.excluded ?? ''
            : '',
        // a border belongs to the identifier it was fetched for
        outline: _cadastral.text.trim() == _outlineId
            ? _outline
            // a merged parcel has borders but no single identifier
            : (p != null && p!.origin.isNotEmpty ? p!.outline : ''),
        origin: p?.origin ?? const [],
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final farm = widget.farm;
    if (!farm.canDeleteParcel(p!.id)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('parcel.in_use'))));
      return;
    }
    final yes = await confirm(
      context,
      t('action.delete'),
      t('action.confirm_delete', {'name': p!.number}),
      t('action.delete'),
    );
    if (!yes || !mounted) return;
    farm.deleteParcel(p!.id);
    Navigator.pop(context);
  }

  Widget _field(
    TextEditingController c,
    String label, {
    String? Function(String)? check,
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
    TextCapitalization capitalization = TextCapitalization.none,
    bool autocorrect = true,
    ValueChanged<String>? onChanged,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: c,
      keyboardType: keyboard,
      inputFormatters: formatters,
      textCapitalization: capitalization,
      autocorrect: autocorrect,
      enableSuggestions: autocorrect,
      textInputAction: TextInputAction.next,
      onChanged: onChanged,
      decoration: InputDecoration(labelText: t(label)),
      validator: check == null ? null : (v) => check(v!.trim()),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final stepped = p == null && inSteps(context);
    final last = !stepped || _step == 2;
    return PopScope(
      canPop: !stepped || _step == 0,
      onPopInvokedWithResult: (done, _) {
        if (!done) setState(() => _step--);
      },
      child: Scaffold(
        bottomNavigationBar: FormFooter(
          label: !last
              ? t('form.next')
              : widget.farm.can('parcel')
              ? t('action.save')
              : null,
          onBack: stepped && _step > 0 ? () => setState(() => _step--) : null,
          onPressed: last
              ? _save
              : () {
                  if (_forms[_step].currentState!.validate()) {
                    setState(() => _step++);
                  }
                },
        ),
        appBar: AppBar(
          actions: [TourButton('parcel', farm: widget.farm)],
          automaticallyImplyLeading: false,
          title: Text(t(p == null ? 'parcel.add' : 'parcel.edit')),
        ),
        body: PageBody(
          children: [
            if (stepped) StepBar(current: _step, count: 3),
            StepPane(
              form: _forms[0],
              visible: !stepped || _step == 0,
              children: [
                TourMark(
                  'parcel.number',
                  child: _field(
                    _number,
                    'parcel.number',
                    // digits with a slash, as in 123/4
                    keyboard: TextInputType.datetime,
                    check: (v) => v.isEmpty
                        ? t('error.required')
                        : _duplicate()
                        ? t('parcel.duplicate')
                        : null,
                  ),
                ),
                _field(
                  _area,
                  'parcel.area',
                  keyboard: decimalKeyboard,
                  formatters: decimalInput,
                  check: (v) =>
                      parseHectares(v) == null ? t('error.area') : null,
                ),
                _field(
                  _cadastral,
                  'parcel.cadastral_id',
                  keyboard: TextInputType.visiblePassword,
                  autocorrect: false,
                  check: _checkId,
                  onChanged: (v) {
                    final number = numberFromCadastralId(v);
                    if (number != null && _number.text.trim().isEmpty) {
                      _number.text = number;
                    }
                  },
                ),
                TourMark(
                  'parcel.fetch',
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: OutlinedButton(
                      onPressed: _loading ? null : _fetch,
                      child: Text(t(_loading ? 'uldk.loading' : 'uldk.fetch')),
                    ),
                  ),
                ),
              ],
            ),
            StepPane(
              form: _forms[1],
              visible: !stepped || _step == 1,
              children: [
                for (final (controller, label, known) in [
                  (
                    _precinct,
                    'parcel.precinct',
                    _others.map((x) => x.precinct),
                  ),
                  (_commune, 'parcel.commune', _others.map((x) => x.commune)),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SuggestField(
                      controller: controller,
                      label: t(label),
                      options: suggestions(known),
                      capitalization: TextCapitalization.words,
                    ),
                  ),
                _field(
                  _arable,
                  'parcel.arable',
                  keyboard: decimalKeyboard,
                  formatters: decimalInput,
                ),
              ],
            ),
            StepPane(
              form: _forms[2],
              visible: !stepped || _step == 2,
              children: [
                _field(
                  _soil,
                  'parcel.soil',
                  autocorrect: false,
                  capitalization: TextCapitalization.none,
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: OutlinedButton(
                    onPressed: _loading ? null : _fetchSoil,
                    child: Text(
                      t(_loading ? 'uldk.loading' : 'soil_class.fetch'),
                    ),
                  ),
                ),
                _field(
                  _name,
                  'parcel.name',
                  capitalization: TextCapitalization.sentences,
                ),
                DropdownButtonFormField<NearWater>(
                  initialValue: _water,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: t('parcel.water')),
                  items: [
                    for (final w in NearWater.values)
                      DropdownMenuItem(
                        value: w,
                        child: Text(t('parcel.water.${w.name}')),
                      ),
                  ],
                  onChanged: (v) => _water = v!,
                ),
                SwitchListTile(
                  title: Text(t('parcel.slope')),
                  value: _slope,
                  onChanged: (v) => setState(() => _slope = v),
                ),
                gap,
                if (widget.farm.can('parcel'))
                  FilledButton(onPressed: _save, child: Text(t('action.save'))),
                if (p != null) ...[
                  gap,
                  if (widget.farm.can('parcel') && widget.farm.can('crop'))
                    OutlinedButton.icon(
                      icon: const Icon(Icons.call_split),
                      label: Text(t('split.open')),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              SplitParcelPage(farm: widget.farm, parcel: p!),
                        ),
                      ),
                    ),
                  gap,
                  if (widget.farm.can('parcel') && widget.farm.can('crop'))
                    OutlinedButton.icon(
                      icon: const Icon(Icons.crop),
                      label: Text(t('cut.open')),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              CutPage(farm: widget.farm, parcel: p!),
                        ),
                      ),
                    ),
                  if (widget.farm.parcels.length > 1) ...[
                    gap,
                    if (widget.farm.can('parcel') && widget.farm.can('crop'))
                      OutlinedButton.icon(
                        icon: const Icon(Icons.call_merge),
                        label: Text(t('merge.open')),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                MergeParcelsPage(farm: widget.farm, parcel: p!),
                          ),
                        ),
                      ),
                  ],
                  gap,
                  if (widget.farm.mayRemove('parcel'))
                    OutlinedButton(
                      onPressed: _delete,
                      child: Text(t('action.delete')),
                    ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
