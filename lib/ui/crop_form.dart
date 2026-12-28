import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import 'end_crop_page.dart';
import 'widgets.dart';

class _Part {
  _Part(this.parcelId, [String area = ''])
    : area = TextEditingController(text: area);

  String parcelId;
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
  late final List<Parcel> _parcels = widget.farm.parcels;
  late final _name = TextEditingController(text: c?.name);
  late final _label = TextEditingController(text: c?.plotLabel);
  late final _eppo = TextEditingController(text: c?.eppo);
  late final _variety = TextEditingController(text: c?.variety);
  late CropKind _kind = c?.kind ?? CropKind.main;
  late DateTime? _sownOn = c?.sownOn;
  late final List<_Part> _parts = c == null
      ? [_Part(widget.parcelId ?? _parcels.first.id)]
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
  );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final crop = _build();
    final others = widget.farm.crops.where((x) => x.id != crop.id);
    final warnings = <String>[];
    for (final part in crop.parts) {
      final parcel = _parcel(part.parcelId);
      final used = peakUsage(parcel.id, [...others, crop]);
      if (used > parcel.area) {
        warnings.add(
          '${t('parcel.title', {'number': parcel.number})}: '
          '${t('parcel.over', {'used': formatHectares(used), 'area': formatHectares(parcel.area)})}',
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
    bool required = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      decoration: InputDecoration(labelText: t(label)),
      validator: required
          ? (v) => v!.trim().isEmpty ? t('error.required') : null
          : null,
    ),
  );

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
              onChanged: (v) => setState(() => part.parcelId = v!),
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
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(labelText: t('crop.part_area')),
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
      appBar: AppBar(title: Text(t(crop == null ? 'crop.add' : 'crop.edit'))),
      body: Form(
        key: _form,
        child: PageBody(
          children: [
            _text(_name, 'crop.name', required: true),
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
            for (var i = 0; i < _parts.length; i++)
              KeyedSubtree(key: ObjectKey(_parts[i]), child: _partRow(i)),
            if (_parts.length < _parcels.length) ...[
              OutlinedButton(
                onPressed: () => setState(
                  () => _parts.add(
                    _Part(
                      _parcels
                          .firstWhere(
                            (p) => !_parts.any((x) => x.parcelId == p.id),
                          )
                          .id,
                    ),
                  ),
                ),
                child: Text(t('crop.add_part')),
              ),
              gap,
            ],
            _text(_label, 'crop.plot_label'),
            _text(_eppo, 'crop.eppo'),
            _text(_variety, 'crop.variety'),
            DateField(
              label: t('crop.sown_on'),
              value: _sownOn,
              onChanged: (d) => setState(() => _sownOn = d),
            ),
            gap,
            FilledButton(onPressed: _save, child: Text(t('action.save'))),
            if (crop != null && !crop.ended) ...[
              gap,
              OutlinedButton(
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => EndCropPage(farm: widget.farm, crop: crop),
                  ),
                ),
                child: Text(t('crop.finish')),
              ),
              gap,
              OutlinedButton(
                onPressed: _delete,
                child: Text(t('action.delete')),
              ),
            ],
            if (crop != null && crop.ended) ...[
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
