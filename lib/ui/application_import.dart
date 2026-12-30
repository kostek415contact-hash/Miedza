import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/application_place.dart';
import '../data/farm.dart';
import '../data/store.dart';
import '../domain/application_gml.dart';
import '../domain/crop_catalog.dart';
import '../domain/geo.dart';
import '../domain/models.dart';
import '../domain/schemes.dart';
import '../l10n/strings.dart';
import 'widgets.dart';

/// Picks the GML of the application and shows what it holds before anything
/// is saved.
Future<void> importApplication(BuildContext context, Farm farm) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  try {
    final picked = await FilePicker.pickFile();
    if (picked == null) return;
    final text = utf8.decode(await picked.readAsBytes(), allowMalformed: true);
    final List<DeclaredParcel> parcels;
    try {
      parcels = readApplicationGml(text);
    } on FormatException {
      // not the application: maybe the border of one parcel
      final border = readParcelGml(text, picked.name);
      if (!farm.can('parcel') || !context.mounted) return;
      if (await confirm(
        context,
        t('import.border.title', {'number': border.number}),
        t('import.border.text', {'area': formatHectares(border.area)}),
        t('action.save'),
      )) {
        saveParcelBorder(farm, border);
        messenger.showSnackBar(
          SnackBar(content: Text(t('import.border.done'))),
        );
      }
      return;
    }
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => ApplicationImportPage(farm: farm, declared: parcels),
      ),
    );
  } on FormatException {
    messenger.showSnackBar(SnackBar(content: Text(t('import.not_gml'))));
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(t('file.error', {'error': e}))),
    );
  }
}

class ApplicationImportPage extends StatefulWidget {
  const ApplicationImportPage({
    super.key,
    required this.farm,
    required this.declared,
  });

  final Farm farm;
  final List<DeclaredParcel> declared;

  @override
  State<ApplicationImportPage> createState() => _ApplicationImportPageState();
}

class _ApplicationImportPageState extends State<ApplicationImportPage> {
  Farm get farm => widget.farm;

  /// Chosen crop name by parcel letter; empty adds only the parcel.
  late final _crops = {
    for (final d in widget.declared) d.label: _known(d.crop),
  };

  /// Counts the choices from the list, to show them in the field.
  final _picked = <String, int>{};

  /// What each code of an eco-scheme in the file means here.
  final _schemes = <String, EcoScheme?>{};

  late final List<String> _codes = {
    for (final d in widget.declared) ...d.ecoSchemes,
  }.toList()..sort();

  String _known(String name) => cropCatalog.keys
      .map((k) => t(k))
      .firstWhere(
        (n) => n.toLowerCase() == name.toLowerCase(),
        orElse: () => name,
      );

  /// The parcel of the farm on which [d] lies.
  Parcel? _parcelOf(DeclaredParcel d) {
    final centre = d.centre;
    for (final p in farm.parcels) {
      if (centre != null && insideOutline(centre, parseOutline(p.outline))) {
        return p;
      }
      if (p.number == d.label) return p;
    }
    return null;
  }

  void _save() {
    var added = 0;
    final declared = <String, Set<EcoScheme>>{};
    for (final d in widget.declared) {
      var parcel = _parcelOf(d);
      if (parcel == null) {
        parcel = Parcel(
          id: Store.newId(),
          number: d.label,
          area: d.area,
          name: t('import.parcel_name', {'label': d.label}),
          outline: d.outline,
        );
        farm.saveParcel(parcel);
      }
      (declared[parcel.id] ??= {}).addAll(
        d.ecoSchemes.map((c) => _schemes[c]).nonNulls,
      );
      final name = _crops[d.label]!.trim();
      if (name.isEmpty) continue;
      // a crop which is there already only gets its drawing, further down
      final exists = farm.crops.any(
        (c) =>
            c.season == farm.season &&
            c.plotLabel == d.label &&
            c.areaOn(parcel!.id) > 0,
      );
      if (exists) continue;
      final key = cropCatalog.keys.where((k) => t(k) == name).firstOrNull;
      farm.saveCrop(
        Crop(
          id: Store.newId(),
          name: name,
          season: farm.season,
          plotLabel: d.label,
          eppo: cropCatalog[key] ?? '',
          parts: [
            CropPart(parcel.id, d.area > parcel.area ? parcel.area : d.area),
          ],
        ),
      );
      added++;
    }
    placeCrops(farm, widget.declared);
    for (final e in declared.entries) {
      if (e.value.isEmpty) continue;
      final before = farm.declarations
          .where((x) => x.season == farm.season && x.parcelId == e.key)
          .firstOrNull;
      farm.saveDeclaration(
        Declaration(
          season: farm.season,
          parcelId: e.key,
          schemes: {...?before?.schemes, ...e.value},
        ),
      );
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t('import.done', {'count': added}))));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('import.title'))),
    body: PageBody(
      children: [
        Text(t('import.intro', {'season': farm.season})),
        gap,
        for (final code in _codes) ...[
          DropdownButtonFormField<EcoScheme?>(
            isExpanded: true,
            initialValue: _schemes[code],
            decoration: InputDecoration(
              labelText: t('import.scheme', {'code': code}),
            ),
            items: [
              DropdownMenuItem(child: Text(t('import.skip'))),
              for (final s in EcoScheme.values)
                DropdownMenuItem(
                  value: s,
                  child: Text(
                    t('scheme.${s.name}'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => _schemes[code] = v,
          ),
          gap,
        ],
        for (final d in widget.declared)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${d.label} · ${formatHectares(d.area)} ha',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    _parcelOf(d) == null
                        ? t('import.new_parcel')
                        : t('import.on_parcel', {
                            'number': _parcelOf(d)!.number,
                          }),
                  ),
                  if ([...d.payments, ...d.ecoSchemes] case final all
                      when all.isNotEmpty)
                    Text(all.join(', ')),
                  TextFormField(
                    initialValue: _crops[d.label],
                    decoration: InputDecoration(
                      labelText: t('import.crop'),
                      suffixIcon: PopupMenuButton<String>(
                        icon: const Icon(Icons.arrow_drop_down),
                        onSelected: (v) => setState(() {
                          _crops[d.label] = v;
                          _picked[d.label] = (_picked[d.label] ?? 0) + 1;
                        }),
                        itemBuilder: (_) => [
                          for (final k in cropCatalog.keys)
                            PopupMenuItem(value: t(k), child: Text(t(k))),
                        ],
                      ),
                    ),
                    key: ValueKey('${d.label} ${_picked[d.label]}'),
                    onChanged: (v) => _crops[d.label] = v,
                  ),
                ],
              ),
            ),
          ),
        gap,
        if (widget.farm.can('parcel') && widget.farm.can('crop'))
          FilledButton(onPressed: _save, child: Text(t('import.save'))),
      ],
    ),
  );
}
