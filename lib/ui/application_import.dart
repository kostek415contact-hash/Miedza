import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/application_pdf_import.dart';
import '../data/application_place.dart';
import '../data/farm.dart';
import '../data/land_register.dart';
import '../data/store.dart';
import '../domain/application_gml.dart';
import '../domain/application_info.dart';
import '../domain/crop_catalog.dart';
import '../domain/declared_crops.dart';
import '../domain/geo.dart';
import '../domain/models.dart';
import '../domain/schemes.dart';
import '../domain/shapes.dart';
import '../l10n/strings.dart';
import 'application_summary.dart';
import 'outline_page.dart';
import 'widgets.dart';
import 'zoom_map.dart';

/// Picks the GML of the application and shows what it holds before anything
/// is saved.
Future<void> importApplication(BuildContext context, Farm farm) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  try {
    final picked = await FilePicker.pickFile();
    if (picked == null) return;
    if (picked.name.toLowerCase().endsWith('.pdf')) {
      if (context.mounted) {
        await importApplicationPdf(context, farm, picked.path!);
      }
      return;
    }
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

/// Reads the whole application: its season, crops, parcels and maps.
Future<void> importApplicationPdf(
  BuildContext context,
  Farm farm,
  String path,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            gap,
            Text(t('import.pdf.reading')),
          ],
        ),
      ),
    ),
  );
  final PdfApplication read;
  try {
    read = await readApplicationPdfFile(path, farm);
  } on FormatException {
    messenger.showSnackBar(SnackBar(content: Text(t('import.not_pdf'))));
    return;
  } finally {
    navigator.pop();
  }
  farm.setSeason(read.season);
  await navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => ApplicationImportPage(
        farm: farm,
        declared: read.parcels,
        undrawn: read.undrawn,
        info: read.info,
      ),
    ),
  );
}

class ApplicationImportPage extends StatefulWidget {
  const ApplicationImportPage({
    super.key,
    required this.farm,
    required this.declared,
    this.undrawn = const [],
    this.info,
    this.soil = fetchLandClasses,
  });

  /// Asks the land register about the classes of a parcel.
  final Future<String> Function(String id, String outline) soil;

  /// Payments and numbers read from a PDF.
  final ApplicationInfo? info;

  final Farm farm;
  final List<DeclaredParcel> declared;

  /// Letters of the crops the maps of a PDF did not give.
  final List<String> undrawn;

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
  late final _schemes = <String, EcoScheme?>{
    for (final d in widget.declared)
      for (final c in d.ecoSchemes) c: _meaning[c],
  };

  static const _meaning = {
    'E_MPW': EcoScheme.catchCrop,
    'E_WSG': EcoScheme.straw,
  };

  late final List<String> _codes = {
    for (final d in widget.declared) ...d.ecoSchemes,
  }.toList()..sort();

  String _known(String name) => cropCatalog.keys
      .map((k) => t(k))
      .firstWhere(
        (n) => n.toLowerCase() == name.toLowerCase(),
        orElse: () => name,
      );

  /// Whether drawings made before give way to the ones read from the file.
  var _replace = true;

  /// Whether parcels get the farmed area the application gives them.
  var _useAreas = true;

  /// Drawings corrected by hand, by the letter of the crop.
  final _edited = <String, List<List<GeoPoint>>>{};

  List<DeclaredParcel> get _declared => [
    for (final d in widget.declared)
      if (_edited[d.label] case final rings?) d.withRings(rings) else d,
  ];

  Future<void> _draw(DeclaredParcel d) async {
    final ring = await Navigator.of(context).push<List<GeoPoint>>(
      MaterialPageRoute(
        builder: (_) => OutlinePage(
          title: '${d.label} ${_crops[d.label]}'.trim(),
          area: d.area,
          ring: d.rings.firstOrNull ?? const [],
          parcels: _borders,
          others: [
            for (final o in _declared)
              if (o.label != d.label && o.rings.isNotEmpty) o.rings,
          ],
        ),
      ),
    );
    if (ring == null || !mounted) return;
    setState(() => _edited[d.label] = [ring, ...d.rings.skip(1)]);
  }

  /// The borders known before saving: of the file and of the farm.
  late final List<List<List<GeoPoint>>> _borders = [
    for (final d in widget.declared)
      if (d.border case final b?) parseOutline(b.outline),
    for (final p in farm.parcels)
      if (p.outline.isNotEmpty &&
          widget.declared.any((d) => _parcelOf(d)?.id == p.id))
        parseOutline(p.outline),
  ];

  /// The parcel of the farm on which [d] lies.
  Parcel? _parcelOf(DeclaredParcel d) {
    if (d.parcelNumber.isNotEmpty) {
      return farm.parcels
          .where(
            (p) => p.cadastralId.isNotEmpty && d.parcelId.isNotEmpty
                ? p.cadastralId == d.parcelId
                : p.number == d.parcelNumber,
          )
          .firstOrNull;
    }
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
    final unclassed = <String>{};
    // the parcels of a PDF first, so that their crops find them
    final declaredNow = _declared;
    final borders = {for (final d in widget.declared) ?d.border};
    for (final b in borders) {
      saveParcelBorder(farm, b);
    }
    for (final d in widget.declared) {
      var parcel = _parcelOf(d);
      if (parcel == null) {
        parcel = Parcel(
          id: Store.newId(),
          number: d.parcelNumber.isEmpty ? d.label : d.parcelNumber,
          // a PDF lists several crops of one cadastral parcel
          area: d.parcelNumber.isEmpty
              ? d.area
              : widget.declared
                    .where((x) => x.parcelNumber == d.parcelNumber)
                    .fold(0, (sum, x) => sum + x.area),
          cadastralId: d.parcelId,
          precinct: d.land?.precinct ?? '',
          commune: d.land?.commune ?? '',
          province: d.land?.province ?? '',
          county: d.land?.county ?? '',
          name: d.parcelNumber.isEmpty
              ? t('import.parcel_name', {'label': d.label})
              : '',
          // the drawing of one crop is not the border of the parcel
          outline: d.parcelNumber.isEmpty ? d.outline : '',
        );
        farm.saveParcel(parcel);
      }
      if (d.land case final land?) {
        final filled = Parcel.fromJson(parcel.id, {
          ...parcel.toJson(),
          if (parcel.precinct.isEmpty) 'precinct': land.precinct,
          if (parcel.commune.isEmpty) 'commune': land.commune,
          'province': land.province,
          'county': land.county,
          if (_useAreas && land.area > 0) 'area': land.area,
        });
        farm.saveParcel(filled);
        parcel = filled;
      }
      if (d.excluded.isNotEmpty && d.excluded != parcel.excluded) {
        parcel = Parcel.fromJson(parcel.id, {
          ...parcel.toJson(),
          'excluded': d.excluded,
        });
        farm.saveParcel(parcel);
      }
      // the classes come from the register, and the import works without it
      if (parcel.soil.isEmpty) unclassed.add(parcel.id);
      (declared[parcel.id] ??= {}).addAll(
        d.ecoSchemes.map((c) => _schemes[c]).nonNulls,
      );
      _saveCatchCrop(d, parcel);
      final name = _crops[d.label]!.trim();
      if (name.isEmpty) continue;
      // a crop which is there already only gets its drawing, further down
      final exists = farm.crops.any(
        (c) =>
            c.season == farm.season &&
            c.kind == CropKind.main &&
            c.plotLabel == d.label &&
            c.areaOn(parcel!.id) > 0,
      );
      if (exists) continue;
      // one downloaded from the agency takes the letter and is not added again
      final downloaded = unlettered(
        farm.crops,
        season: farm.season,
        parcelId: parcel.id,
        area: d.area,
        name: name,
        translate: t,
      );
      if (downloaded != null) {
        farm.saveCrop(
          Crop.fromJson(downloaded.id, {
            ...downloaded.toJson(),
            'plotLabel': d.label,
          }),
        );
        continue;
      }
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
    // what was corrected by hand is meant to be used
    placeCrops(farm, [
      for (final d in declaredNow)
        if (_edited.containsKey(d.label)) d,
    ], replace: true);
    placeCrops(farm, [
      for (final d in declaredNow)
        if (!_edited.containsKey(d.label)) d,
    ], replace: _replace);
    if (widget.info case final info? when !info.isEmpty) {
      farm.saveApplication(info);
    }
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
    unawaited(_fetchClasses(farm, widget.soil, unclassed));
    Navigator.pop(context);
  }

  /// Runs on after the page has closed; a parcel left without a class can ask
  /// for it from its own form.
  static Future<void> _fetchClasses(
    Farm farm,
    Future<String> Function(String id, String outline) ask,
    Set<String> ids,
  ) async {
    for (final id in ids) {
      final before = farm.parcels.where((p) => p.id == id).firstOrNull;
      if (before == null || before.cadastralId.isEmpty) continue;
      try {
        final soil = await ask(before.cadastralId, before.outline);
        final now = farm.parcels.where((p) => p.id == id).firstOrNull;
        if (soil.isEmpty || now == null || now.soil.isNotEmpty) continue;
        farm.saveParcel(Parcel.fromJson(id, {...now.toJson(), 'soil': soil}));
      } catch (_) {
        // the register cannot be reached: the import is done without it
      }
    }
  }

  void _saveCatchCrop(DeclaredParcel d, Parcel parcel) {
    if (d.catchCrop.isEmpty) return;
    final exists = farm.crops.any(
      (c) =>
          c.season == farm.season &&
          c.kind != CropKind.main &&
          c.plotLabel == d.label &&
          c.areaOn(parcel.id) > 0,
    );
    if (exists) return;
    farm.saveCrop(
      Crop(
        id: Store.newId(),
        name: d.catchCrop,
        season: farm.season,
        kind: CropKind.catchCrop,
        plotLabel: d.label,
        parts: [
          CropPart(parcel.id, d.area > parcel.area ? parcel.area : d.area),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('import.title'))),
    body: PageBody(
      children: [
        Text(t('import.intro', {'season': farm.season})),
        if (widget.undrawn.where((l) => !_edited.containsKey(l)).toList()
            case final left when left.isNotEmpty)
          Text(t('import.pdf.undrawn', {'list': left.join(', ')})),
        gap,
        if (_borders.isNotEmpty ||
            _declared.any((d) => d.rings.isNotEmpty)) ...[
          SizedBox(height: 360, child: _Preview(_borders, _declared, _draw)),
          Text(t('import.tap')),
          if (widget.declared.any((d) => d.rings.isNotEmpty))
            SwitchListTile(
              title: Text(t('import.replace')),
              value: _replace,
              onChanged: (v) => setState(() => _replace = v),
            ),
          gap,
        ],
        if (widget.info case final info? when !info.isEmpty) ...[
          ApplicationSummary(info),
          gap,
        ],
        if (widget.declared.any((d) => d.land != null)) ...[
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  title: Text(t('import.areas')),
                  value: _useAreas,
                  onChanged: (v) => setState(() => _useAreas = v),
                ),
                for (final MapEntry(key: number, value: land) in {
                  for (final d in widget.declared) d.parcelNumber: ?d.land,
                }.entries)
                  ListTile(
                    title: Text(
                      t('import.land', {
                        'number': number,
                        'area': formatHectares(land.area),
                      }),
                    ),
                    subtitle: Text(
                      t('import.place', {
                        'precinct': land.precinct,
                        'commune': land.commune,
                        'county': land.county,
                        'province': land.province,
                      }),
                    ),
                  ),
              ],
            ),
          ),
          gap,
        ],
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
                        ? d.parcelNumber.isEmpty
                              ? t('import.new_parcel')
                              : t('import.new_numbered', {
                                  'number': d.parcelNumber,
                                })
                        : t('import.on_parcel', {
                            'number': _parcelOf(d)!.number,
                          }),
                  ),
                  if ([...d.payments, ...d.ecoSchemes] case final all
                      when all.isNotEmpty)
                    Text(all.join(', ')),
                  gap,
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
                  if (d.catchCrop.isNotEmpty)
                    Text(t('import.catch', {'plants': d.catchCrop})),
                  if (_borders.isNotEmpty || d.rings.isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        icon: const Icon(Icons.edit_location_alt_outlined),
                        label: Text(
                          t(
                            d.rings.isEmpty && !_edited.containsKey(d.label)
                                ? 'import.draw'
                                : 'import.redraw',
                          ),
                        ),
                        onPressed: () => _draw(
                          _declared.firstWhere((x) => x.label == d.label),
                        ),
                      ),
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

/// The parcels and the drawings of the file on the map, before they are saved.
class _Preview extends StatelessWidget {
  const _Preview(this.parcels, this.declared, this.onPick);

  final List<List<List<GeoPoint>>> parcels;
  final List<DeclaredParcel> declared;
  final void Function(DeclaredParcel) onPick;

  @override
  Widget build(BuildContext context) => ZoomMap(
    fit: [
      for (final p in parcels) ...p.expand((r) => r),
      for (final d in declared) ...d.rings.expand((r) => r),
    ],
    overlay: (view) =>
        CustomPaint(painter: _PreviewPainter(view, parcels, declared)),
    onTap: (at, view) {
      final p = view.fromCanvas(at.dx, at.dy);
      // the smallest one under the finger: a narrow plot lies beside big ones
      final under = [
        for (final d in declared)
          if (d.rings.isNotEmpty &&
              (insideOutline(p, d.rings) ||
                  snapToBorders(p, [d.rings], 4) != null))
            d,
      ]..sort((a, b) => a.area.compareTo(b.area));
      if (under.isNotEmpty) onPick(under.first);
    },
  );
}

class _PreviewPainter extends CustomPainter {
  const _PreviewPainter(this.view, this.parcels, this.declared);

  final MapView view;
  final List<List<List<GeoPoint>>> parcels;
  final List<DeclaredParcel> declared;

  static const _colours = [
    Color(0x99E2B84F),
    Color(0x998E63CE),
    Color(0x99E0604C),
    Color(0x994FA3E2),
    Color(0x9957C27A),
  ];

  Path _path(List<List<GeoPoint>> rings) {
    final path = Path();
    for (final ring in rings) {
      path.addPolygon([
        for (final p in ring)
          if (view.toCanvas(p) case (final x, final y)) Offset(x, y),
      ], true);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white;
    for (final rings in parcels) {
      canvas.drawPath(_path(rings), line);
    }
    for (final (i, d) in declared.indexed) {
      if (d.rings.isEmpty) continue;
      final path = _path(d.rings);
      canvas.drawPath(path, Paint()..color = _colours[i % _colours.length]);
      canvas.drawPath(path, line);
      final label = TextPainter(
        text: TextSpan(
          text: d.label,
          style: const TextStyle(
            color: Colors.black,
            backgroundColor: Color(0xCCFFFFFF),
            fontWeight: FontWeight.w800,
            fontSize: 14,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(
        canvas,
        path.getBounds().center - Offset(label.width / 2, label.height / 2),
      );
    }
  }

  @override
  bool shouldRepaint(_PreviewPainter old) => true;
}
