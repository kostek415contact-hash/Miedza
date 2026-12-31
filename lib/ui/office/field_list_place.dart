import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/imports/application_place.dart';
import '../../data/core/farm.dart';
import '../../data/maps/uldk.dart';
import '../../domain/office/application_gml.dart';
import '../../domain/records/autofill.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';
import 'application_import.dart';
import '../fields/shape_page.dart';
import '../common/stage.dart';
import '../common/widgets.dart';

/// The border and data of one parcel from the public parcel service.
typedef ParcelLookup = Future<(UldkParcel, String)?> Function(String id);

Future<(UldkParcel, String)?> lookupParcel(String id) async {
  final found = await fetchParcel(id);
  if (found == null) return null;
  return (found, await fetchOutline(id) ?? '');
}

/// The step after an imported list: the borders of its parcels are fetched and
/// every crop can be drawn where it grows.
class FieldListPlacePage extends StatefulWidget {
  const FieldListPlacePage({
    super.key,
    required this.farm,
    required this.parcelIds,
    this.lookup = lookupParcel,
  });

  final Farm farm;
  final Set<String> parcelIds;
  final ParcelLookup lookup;

  @override
  State<FieldListPlacePage> createState() => _PlaceState();
}

class _PlaceState extends State<FieldListPlacePage> {
  final _precinct = TextEditingController();
  var _busy = false;
  final _failed = <String>{};

  Farm get farm => widget.farm;

  List<Parcel> get _parcels => [
    for (final p in farm.allParcels)
      if (widget.parcelIds.contains(p.id)) p,
  ];

  /// The full identifier of a parcel: its own, or the one of the precinct
  /// typed here with its number.
  String? _idOf(Parcel p) {
    final id = completeCadastralId(
      p.cadastralId.isNotEmpty ? p.cadastralId : _precinct.text.trim(),
      p.number,
    );
    return numberFromCadastralId(id) == p.number ? id : null;
  }

  @override
  void initState() {
    super.initState();
    // the precinct of a parcel already known is most likely the same
    for (final p in farm.parcels) {
      final dot = p.cadastralId.lastIndexOf('.');
      if (dot > 0) {
        _precinct.text = p.cadastralId.substring(0, dot);
        break;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  @override
  void dispose() {
    _precinct.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    if (_busy || !mounted || !farm.can('parcel')) return;
    setState(() {
      _busy = true;
      _failed.clear();
    });
    for (final p in _parcels) {
      final id = _idOf(p);
      if (p.outline.isNotEmpty || id == null) continue;
      try {
        final answer = await widget.lookup(id);
        if (!mounted) return;
        if (answer == null || answer.$2.isEmpty) {
          _failed.add(p.id);
          continue;
        }
        final (found, outline) = answer;
        final area = found.mapArea ?? 0;
        farm.saveParcel(
          Parcel.fromJson(p.id, {
            ...p.toJson(),
            'cadastral_id': id,
            'outline': outline,
            if (p.precinct.isEmpty) 'precinct': found.precinct,
            if (p.commune.isEmpty) 'commune': found.commune,
            // the list only says how much of the parcel is used
            if (area > p.area) 'area': area,
          }),
        );
      } catch (_) {
        if (!mounted) return;
        _failed.add(p.id);
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  /// The application file knows where every crop lies.
  Future<void> _fromApplication(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) =>
        messenger.showSnackBar(SnackBar(content: Text(text)));
    try {
      final picked = await FilePicker.pickFile();
      if (picked == null) return;
      if (picked.name.toLowerCase().endsWith('.pdf')) {
        if (context.mounted) {
          await importApplicationPdf(context, farm, picked.path!);
        }
        return;
      }
      final text = utf8.decode(
        await picked.readAsBytes(),
        allowMalformed: true,
      );
      final List<DeclaredParcel> declared;
      try {
        declared = readApplicationGml(text);
      } on FormatException {
        // the border of one parcel
        saveParcelBorder(farm, readParcelGml(text, picked.name));
        say(t('import.border.done'));
        return;
      }
      say(t('list.place.placed', {'count': placeCrops(farm, declared)}));
    } on FormatException {
      say(t('import.not_gml'));
    } catch (e) {
      say(t('file.error', {'error': e}));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final parcels = _parcels;
      final missing = parcels.any((p) => p.outline.isEmpty);
      final crops = [
        for (final c in farm.crops)
          if (c.parts.any((x) => widget.parcelIds.contains(x.parcelId))) c,
      ]..sort((a, b) => b.season.compareTo(a.season));
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('list.place.title')),
        ),
        bottomNavigationBar: const FormFooter(),
        body: PageBody(
          children: [
            if (_busy) ...[
              Text(t('uldk.loading')),
              const LinearProgressIndicator(),
              gap,
            ],
            if (missing && !_busy) ...[
              Text(t('list.place.precinct_tip')),
              gap,
              TextField(
                controller: _precinct,
                decoration: InputDecoration(
                  labelText: t('list.place.precinct'),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _fetch,
                icon: const Icon(Icons.download),
                label: Text(t('list.place.fetch')),
              ),
              gap,
            ],
            for (final p in parcels)
              Text(
                '${p.number}: '
                '${t(p.outline.isNotEmpty
                    ? 'list.place.have'
                    : _failed.contains(p.id)
                    ? 'list.place.failed'
                    : 'list.place.none')}',
              ),
            gap,
            if (farm.can('crop')) ...[
              OutlinedButton.icon(
                onPressed: () => _fromApplication(context),
                icon: const Icon(Icons.map_outlined),
                label: Text(t('list.place.gml')),
              ),
              Text(t('list.place.gml_tip', {'season': farm.season})),
              gap,
            ],
            Text(t('list.place.crops')),
            const SizedBox(height: 8),
            for (final c in crops)
              Card(
                child: ListTile(
                  leading: Icon(
                    c.shape.isNotEmpty
                        ? Icons.check_circle
                        : Icons.draw_outlined,
                  ),
                  title: Text('${c.plotLabel} ${c.name}'.trim()),
                  subtitle: Text(
                    '${c.season} · ${formatHectares(c.area)} ha · '
                    '${parcels.where((p) => c.areaOn(p.id) > 0).map((p) => p.number).join(', ')}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => CropShapePage(farm: farm, cropId: c.id),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
