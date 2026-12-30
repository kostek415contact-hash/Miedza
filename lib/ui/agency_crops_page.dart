import 'package:material_ui/material_ui.dart';

import '../data/agency_crops.dart';
import '../data/farm.dart';
import '../data/store.dart';
import '../domain/crop_catalog.dart';
import '../domain/declared_crops.dart';
import '../domain/geo.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import 'widgets.dart';

/// The crop of the farm which a declared one is the same as: of the season, a
/// main crop, sharing a parcel, of the same plant.
Crop? sameCrop(Farm farm, OwnCrop own, int year) {
  final name = agencyCropName(own.crop.plant);
  final key = catalogKey(name, t);
  final candidates = [
    for (final c in farm.crops)
      if (c.season == year &&
          c.kind == CropKind.main &&
          own.parts.any((p) => c.areaOn(p.parcelId) > 0) &&
          (c.name.toLowerCase() == name.toLowerCase() ||
              (key != null && catalogKey(c.name, t) == key)))
        c,
  ];
  int off(Crop c) =>
      (c.parts.fold(0, (s, p) => s + p.area) - own.crop.area).abs();
  candidates.sort((a, b) => off(a).compareTo(off(b)));
  return candidates.firstOrNull;
}

/// Saves the chosen crops: a crop which is there already gets the drawing and
/// the area of the agency, others are added. Returns how many were saved.
int saveAgencyCrops(Farm farm, List<OwnCrop> chosen, int year) {
  final taken = <String>{};
  for (final own in chosen) {
    final old = sameCrop(farm, own, year);
    final shape = outlineText(
      onBorders(own.crop.rings, [
        for (final p in farm.parcels)
          if (own.parts.any((part) => part.parcelId == p.id)) p,
      ]),
    );
    if (old != null && taken.add(old.id)) {
      farm.saveCrop(
        Crop.fromJson(old.id, {
          // a parcel without an outline could not be looked at
          ...old.withParts([
            ...own.parts,
            for (final p in old.parts)
              if (farm.parcels.any(
                (x) => x.id == p.parcelId && x.outline.isEmpty,
              ))
                p,
          ]).toJson(),
          'shape': shape,
        }),
      );
      continue;
    }
    final name = agencyCropName(own.crop.plant);
    farm.saveCrop(
      Crop(
        id: Store.newId(),
        name: name,
        season: year,
        eppo: cropCatalog[catalogKey(name, t)] ?? '',
        parts: own.parts,
        shape: shape,
      ),
    );
  }
  return chosen.length;
}

/// Downloads the crops declared to the agency on the farm's parcels.
class AgencyCropsPage extends StatefulWidget {
  const AgencyCropsPage({
    super.key,
    required this.farm,
    this.fetch = fetchAgencyCrops,
  });

  final Farm farm;
  final Future<List<AgencyCrop>> Function(
    List<String> outlines,
    int year,
    String address,
  )
  fetch;

  @override
  State<AgencyCropsPage> createState() => _AgencyCropsPageState();
}

class _AgencyCropsPageState extends State<AgencyCropsPage> {
  Farm get farm => widget.farm;

  late final List<int> _years = [
    for (var y = farm.today.year; y >= firstAgencyYear; y--) y,
  ];
  late int _year = _years.firstOrNull ?? firstAgencyYear;
  List<OwnCrop>? _found;
  final _skipped = <String>{};
  bool _busy = false;
  String? _error;

  Future<void> _ask() async {
    final year = _year;
    setState(() {
      _busy = true;
      _error = null;
      _found = null;
      _skipped.clear();
    });
    final parcels = farm.parcels.where((p) => p.outline.isNotEmpty).toList();
    try {
      final all = await widget.fetch(
        [for (final p in parcels) p.outline],
        year,
        farm.agencyAddress,
      );
      if (!mounted) return;
      setState(() => _found = ownCrops(all, parcels));
    } catch (e) {
      // the reason as it is, so that a picture of the screen says what failed
      if (mounted) setState(() => _error = '${t('agency.error')}\n$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save() {
    final count = saveAgencyCrops(farm, [
      for (final c in _found!)
        if (!_skipped.contains(c.crop.id)) c,
    ], _year);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t('agency.done', {'count': count}))));
    Navigator.pop(context);
  }

  String _numbers(OwnCrop own) => own.parts
      .map((p) => farm.parcels.where((x) => x.id == p.parcelId).firstOrNull)
      .nonNulls
      .map((p) => p.number)
      .join(', ');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final found = _found;
    final without = farm.parcels.where((p) => p.outline.isEmpty).length;
    return Scaffold(
      appBar: AppBar(title: Text(t('agency.title'))),
      body: PageBody(
        children: [
          Text(t('agency.info')),
          if (without > 0)
            Text(
              t('agency.no_outline', {'count': without}),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final y in _years)
                ChoiceChip(
                  label: Text('$y'),
                  selected: y == _year,
                  onSelected: _busy
                      ? null
                      : (_) => setState(() {
                          _year = y;
                          _found = null;
                        }),
                ),
              FilledButton(
                onPressed: _busy ? null : _ask,
                child: Text(t('agency.fetch')),
              ),
            ],
          ),
          if (_busy) ...[
            const LinearProgressIndicator(),
            Text(t('agency.slow')),
          ],
          if (_error case final e?)
            Text(e, style: TextStyle(color: theme.colorScheme.error)),
          if (found != null && found.isEmpty) Text(t('agency.none')),
          if (found != null)
            for (final own in found)
              CheckboxListTile(
                value: !_skipped.contains(own.crop.id),
                onChanged: (v) => setState(
                  () => v!
                      ? _skipped.remove(own.crop.id)
                      : _skipped.add(own.crop.id),
                ),
                title: Text(
                  '${agencyCropName(own.crop.plant)} · ${formatArea(own.crop.area * 100.0)}',
                ),
                subtitle: Text(
                  '${t('agency.parcel', {'number': _numbers(own)})} · '
                  '${t(sameCrop(farm, own, _year) == null ? 'agency.new' : 'agency.update')}',
                ),
              ),
          if (found != null && found.length > _skipped.length)
            FilledButton(onPressed: _save, child: Text(t('agency.save'))),
        ],
      ),
    );
  }
}
