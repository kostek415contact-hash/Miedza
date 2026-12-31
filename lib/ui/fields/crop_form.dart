import 'make_room.dart';
import '../../domain/fields/geo.dart';

import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/core/store.dart';
import '../../domain/records/autofill.dart';
import '../../domain/office/checks.dart';
import '../../domain/fields/crop_catalog.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';
import 'end_crop_page.dart';
import 'parcel_balance.dart';
import 'shape_page.dart';
import '../records/treatment_form.dart';
import '../common/widgets.dart';
import '../records/work_pages.dart';
import '../common/stage.dart';

class _Part {
  _Part(this.parcelId, [String area = '', this.auto = ''])
    : area = TextEditingController(text: area);

  /// A part of a new crop, filled with the area still free on the parcel.
  factory _Part.suggested(Parcel parcel, Iterable<Crop> season) {
    final free = freeArea(parcel, season);
    final text = free > 0 ? formatHectares(free) : '';
    return _Part(parcel.id, text, text);
  }

  String parcelId;

  /// The text filled in by the app; the field follows the parcel while it
  /// still holds it.
  String auto;
  final TextEditingController area;
}

class CropForm extends StatefulWidget {
  const CropForm({super.key, required this.farm, this.crop, this.parcelId});

  final Farm farm;
  final Crop? crop;

  /// Preselected parcel for a new crop.
  final String? parcelId;

  @override
  State<CropForm> createState() => _CropFormState();
}

class _CropFormState extends State<CropForm> {
  final _form = GlobalKey<FormState>();
  late final c = widget.crop;
  // an old crop may lie on a parcel which has been split or merged since
  late final List<Parcel> _parcels = [
    for (final p in widget.farm.allParcels)
      if (p.retired == null || (c?.areaOn(p.id) ?? 0) > 0) p,
  ];
  late final _name = TextEditingController(text: c?.name);
  late final List<Crop> _known = widget.farm.crops;
  late final List<Crop> _season = [
    for (final x in _known)
      if (x.season == (c?.season ?? widget.farm.season)) x,
  ];
  late final _label = TextEditingController(
    text: c?.plotLabel ?? nextPlotLabel(_season),
  );
  late final _eppo = TextEditingController(text: c?.eppo);
  late final _variety = TextEditingController(text: c?.variety);
  late CropKind _kind = c?.kind ?? CropKind.main;
  late DateTime? _sownOn = c?.sownOn;
  late final List<_Part> _parts = c == null
      ? [
          _Part.suggested(
            _parcel(widget.parcelId ?? _parcels.first.id),
            _season,
          ),
        ]
      : [for (final p in c!.parts) _Part(p.parcelId, formatHectares(p.area))];

  @override
  void dispose() {
    for (final x in [_name, _label, _eppo, _variety]) {
      x.dispose();
    }
    for (final part in _parts) {
      part.area.dispose();
    }
    super.dispose();
  }

  Parcel _parcel(String id) => _parcels.firstWhere((p) => p.id == id);

  /// What was marked on the map: the outline and the parts it gave.
  (String, List<CropPart>)? _drawn;

  /// The outline still matching the typed parts, empty if none.
  String get _shape {
    final drawn = _drawn;
    if (drawn == null) return _retyped ? '' : c?.shape ?? '';
    final same =
        drawn.$2.length == _parts.length &&
        drawn.$2.every(
          (d) => _parts.any(
            (p) =>
                p.parcelId == d.parcelId &&
                parseHectares(p.area.text) == d.area,
          ),
        );
    return same ? drawn.$1 : '';
  }

  /// Puts other parts into the form.
  void _setParts(List<_Part> parts) {
    final old = [..._parts];
    setState(() {
      _parts
        ..clear()
        ..addAll(parts);
    });
    // the fields let go of them only after this frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final p in old) {
        p.area.dispose();
      }
    });
  }

  void _whole() {
    _drawn = null;
    _setParts([
      for (final p in _parts)
        _Part(p.parcelId, formatHectares(_parcel(p.parcelId).usable)),
    ]);
  }

  Future<void> _onMap() async {
    final draft = Crop(
      id: c?.id ?? '',
      name: _name.text.trim(),
      season: c?.season ?? widget.farm.season,
      parts: [
        for (final p in _parts) CropPart(p.parcelId, _parcel(p.parcelId).area),
      ],
      kind: _kind,
    );
    final picked = await Navigator.push<(List<CropPart>, String)>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CropShapePage(farm: widget.farm, cropId: draft.id, draft: draft),
      ),
    );
    if (picked == null || !mounted) return;
    final (parts, shape) = picked;
    _drawn = (shape, parts);
    _setParts([
      for (final p in parts) _Part(p.parcelId, formatHectares(p.area)),
    ]);
  }

  String _autoEppo = '';

  /// Fills the EPPO code from an earlier crop of the same name or from the
  /// catalog, unless the user has typed their own.
  void _nameChanged(String text) {
    final name = text.trim().toLowerCase();
    var code = _known
        .where((x) => x.name.toLowerCase() == name && x.eppo.isNotEmpty)
        .map((x) => x.eppo)
        .firstOrNull;
    code ??= cropCatalog.entries
        .where((e) => t(e.key).toLowerCase() == name)
        .map((e) => e.value)
        .firstOrNull;
    if (_eppo.text.isEmpty || _eppo.text == _autoEppo) {
      _eppo.text = _autoEppo = code ?? '';
    }
    setState(() {}); // variety suggestions depend on the name
  }

  Crop _build() => Crop(
    id: c?.id ?? Store.newId(),
    name: _name.text.trim(),
    season: c?.season ?? widget.farm.season,
    parts: [
      for (final p in _parts) CropPart(p.parcelId, parseHectares(p.area.text)!),
    ],
    kind: _kind,
    plotLabel: _label.text.trim().toUpperCase(),
    eppo: _eppo.text.trim().toUpperCase(),
    variety: _variety.text.trim(),
    sownOn: _sownOn,
    endedOn: c?.endedOn,
    endKind: c?.endKind,
    yieldPerHa: c?.yieldPerHa ?? '',
    residue: c?.residue ?? '',
    // a typed area no longer matches the drawing
    shape: _shape,
    origin: c?.origin ?? const [],
  );

  bool get _retyped {
    final old = c;
    if (old == null) return false;
    return old.parts.length != _parts.length ||
        _parts.any((p) => old.areaOn(p.parcelId) != parseHectares(p.area.text));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final crop = _build();
    // a new drawing takes its ground from what grows there already
    var carved = const <Crop>[];
    if (crop.shape.isNotEmpty && crop.shape != c?.shape) {
      final made = await makeRoomFor(
        context,
        widget.farm,
        crop,
        parseOutline(crop.shape),
        title: t('overlap.title'),
      );
      if (made == null || !mounted) return;
      carved = made;
    }
    final others = [
      for (final x in widget.farm.crops)
        if (x.id != crop.id) carved.where((y) => y.id == x.id).firstOrNull ?? x,
    ];
    final warnings = <String>[];
    for (final part in crop.parts) {
      final parcel = _parcel(part.parcelId);
      final used = peakUsage(parcel.id, [...others, crop]);
      if (parcel.overKey(used) case final over?) {
        final limit = over == 'parcel.over' ? parcel.area : parcel.usable;
        warnings.add(
          '${t('parcel.title', {'number': parcel.number})}: '
          '${t(over, {'used': formatHectares(used), 'area': formatHectares(limit)})}',
        );
      }
    }
    if (warnings.isNotEmpty) {
      final yes = await confirm(
        context,
        t('crop.over_title'),
        '${warnings.join('\n')}\n\n${t('crop.over_confirm')}',
        t('action.save'),
      );
      if (!yes || !mounted) return;
    }
    carved.forEach(widget.farm.saveCrop);
    widget.farm.saveCrop(crop);
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final yes = await confirm(
      context,
      t('action.delete'),
      t('action.confirm_delete', {'name': c!.name}),
      t('action.delete'),
    );
    if (!yes || !mounted) return;
    widget.farm.deleteCrop(c!);
    Navigator.pop(context);
  }

  Widget _text(
    TextEditingController controller,
    String label, {
    FormFieldValidator<String>? check,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      textCapitalization: TextCapitalization.characters,
      textInputAction: TextInputAction.next,
      autocorrect: false,
      enableSuggestions: false,
      validator: check,
      decoration: InputDecoration(labelText: t(label)),
    ),
  );

  /// Whether this crop and the others still fit on the parcel of part [i].
  Widget _balance(int i) {
    final part = _parts[i];
    final area = parseHectares(part.area.text);
    final draft = Crop(
      id: c?.id ?? '',
      name: _name.text.trim(),
      season: c?.season ?? widget.farm.season,
      kind: _kind,
      sownOn: _sownOn,
      endedOn: c?.endedOn,
      parts: [if (area != null) CropPart(part.parcelId, area)],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ParcelBalance(
        parcel: _parcel(part.parcelId),
        crops: [
          for (final x in _season)
            if (x.id != draft.id) x,
          draft,
        ],
      ),
    );
  }

  Widget _partRow(int i) {
    final part = _parts[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: DropdownButtonFormField<String>(
              initialValue: part.parcelId,
              isExpanded: true,
              decoration: InputDecoration(labelText: t('crop.parcel')),
              items: [
                for (final p in _parcels)
                  DropdownMenuItem(
                    value: p.id,
                    child: Text(
                      '${p.number} (${formatHectares(p.area)} ha)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() {
                part.parcelId = v!;
                if (c == null && part.area.text == part.auto) {
                  final next = _Part.suggested(_parcel(v), _season);
                  part.area.text = part.auto = next.auto;
                }
              }),
              validator: (v) => _parts.take(i).any((p) => p.parcelId == v)
                  ? t('crop.part_twice')
                  : null,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextFormField(
              controller: part.area,
              keyboardType: decimalKeyboard,
              inputFormatters: decimalInput,
              // the same area in ares, readable for small ones
              decoration: InputDecoration(
                labelText: t('crop.part_area'),
                helperText: switch (parseHectares(part.area.text)) {
                  final a? when a < 100 => '= $a a',
                  _ => null,
                },
              ),
              onChanged: (_) => setState(() {}),
              validator: (v) {
                final area = parseHectares(v!);
                if (area == null) return t('error.area');
                return area > _parcel(part.parcelId).area
                    ? t('crop.part_too_big')
                    : null;
              },
            ),
          ),
          if (i > 0)
            IconButton(
              tooltip: t('action.delete'),
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _parts.removeAt(i)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final crop = c;
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t(crop == null ? 'crop.add' : 'crop.edit')),
      ),
      body: Form(
        key: _form,
        child: PageBody(
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SuggestField(
                controller: _name,
                label: t('crop.name'),
                options: {
                  ...suggestions(_known.map((x) => x.name)),
                  for (final key in cropCatalog.keys) t(key),
                }.toList(),
                onChanged: _nameChanged,
                validator: (v) =>
                    v!.trim().isEmpty ? t('error.required') : null,
              ),
            ),
            DropdownButtonFormField<CropKind>(
              initialValue: _kind,
              decoration: InputDecoration(labelText: t('crop.kind')),
              items: [
                for (final k in CropKind.values)
                  DropdownMenuItem(
                    value: k,
                    child: Text(t('crop.kind.${k.name}')),
                  ),
              ],
              onChanged: (v) => _kind = v!,
            ),
            gap,
            Text(
              t('crop.parts'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            gap,
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _whole,
                    icon: const Icon(Icons.select_all),
                    label: Text(t('crop.whole')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed:
                        widget.farm.parcels.any((p) => p.outline.isNotEmpty)
                        ? _onMap
                        : null,
                    icon: const Icon(Icons.draw),
                    label: Text(t('crop.on_map')),
                  ),
                ),
              ],
            ),
            gap,
            for (var i = 0; i < _parts.length; i++) ...[
              KeyedSubtree(key: ObjectKey(_parts[i]), child: _partRow(i)),
              _balance(i),
            ],
            if (_parts.length < _parcels.length) ...[
              OutlinedButton(
                onPressed: () => setState(
                  () => _parts.add(
                    _Part.suggested(
                      _parcels.firstWhere(
                        (p) => !_parts.any((x) => x.parcelId == p.id),
                      ),
                      _season,
                    ),
                  ),
                ),
                child: Text(t('crop.add_part')),
              ),
              gap,
            ],
            _text(_label, 'crop.plot_label'),
            _text(
              _eppo,
              'crop.eppo',
              check: (v) => isEppo(v!) ? null : t('check.eppo'),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SuggestField(
                controller: _variety,
                label: t('crop.variety'),
                options: suggestions(
                  _known
                      .where(
                        (x) =>
                            x.name.toLowerCase() ==
                            _name.text.trim().toLowerCase(),
                      )
                      .map((x) => x.variety),
                ),
                capitalization: TextCapitalization.words,
              ),
            ),
            DateField(
              label: t('crop.sown_on'),
              value: _sownOn,
              onChanged: (d) => setState(() => _sownOn = d),
            ),
            gap,
            if (widget.farm.can('crop'))
              FilledButton(onPressed: _save, child: Text(t('action.save'))),
            if (crop != null) ...[
              gap,
              OutlinedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        WorkPage(farm: widget.farm, cropId: crop.id),
                  ),
                ),
                child: Text(t('work.title')),
              ),
            ],
            if (crop != null && widget.farm.can('crop')) ...[
              gap,
              OutlinedButton.icon(
                icon: const Icon(Icons.map_outlined),
                label: Text(t('shape.open')),
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        CropShapePage(farm: widget.farm, cropId: crop.id),
                  ),
                ),
              ),
            ],
            if (crop != null && !crop.ended) ...[
              gap,
              if (widget.farm.can('treatment'))
                OutlinedButton(
                  onPressed: () => Navigator.pushReplacement(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          TreatmentForm(farm: widget.farm, cropId: crop.id),
                    ),
                  ),
                  child: Text(t('treatment.add')),
                ),
              gap,
              if (widget.farm.can('crop') && widget.farm.can('work'))
                OutlinedButton(
                  onPressed: () => Navigator.pushReplacement(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          EndCropPage(farm: widget.farm, crop: crop),
                    ),
                  ),
                  child: Text(t('crop.finish')),
                ),
              gap,
              if (!widget.farm.mayRemove('crop'))
                gap
              else if (widget.farm.canDeleteCrop(crop))
                OutlinedButton(
                  onPressed: _delete,
                  child: Text(t('action.delete')),
                )
              else
                Text(t('crop.has_treatments')),
            ],
            if (crop != null && crop.ended && widget.farm.can('crop')) ...[
              gap,
              OutlinedButton(
                onPressed: () {
                  widget.farm.saveCrop(crop.reopen());
                  Navigator.pop(context);
                },
                child: Text(t('crop.reopen')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
