import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/device_security.dart';
import '../data/farm.dart';
import '../data/outside.dart';
import '../domain/geo.dart';
import '../domain/models.dart';
import '../domain/outside.dart';
import '../l10n/strings.dart';
import 'links.dart';
import 'widgets.dart';
import 'zoom_map.dart';
import 'stage.dart';

String _tenths(num v) => v.toStringAsFixed(1).replaceAll('.', ',');

/// Warnings, drought, slopes and satellite pictures of the farm.
class OutsidePage extends StatefulWidget {
  const OutsidePage({super.key, required this.farm});

  final Farm farm;

  @override
  State<OutsidePage> createState() => _OutsideState();
}

class _OutsideState extends State<OutsidePage> {
  Farm get farm => widget.farm;

  List<Warning>? _warnings;
  List<Drought>? _drought;
  String _commune = '';
  String? _warningError, _droughtError, _slopeError, _ndviError;
  var _busy = false;

  Set<({String county, String commune})> get _places => {
    for (final p in farm.parcels) ?territory(p.cadastralId),
  };

  @override
  void initState() {
    super.initState();
    _commune = _places.firstOrNull?.commune ?? '';
  }

  Future<void> _run(
    void Function(String? error) keep,
    Future<void> Function() action,
  ) async {
    setState(() {
      _busy = true;
      keep(null);
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => keep(t('outside.failed', {'error': e})));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _loadWarnings() => _run((e) => _warningError = e, () async {
    final found = parseWarnings(await fetchWarnings(), {
      for (final p in _places) p.county,
    }, DateTime.now());
    if (mounted) setState(() => _warnings = found);
  });

  Future<void> _loadDrought() => _run((e) => _droughtError = e, () async {
    _drought = null;
    final found = parseDrought(await fetchDrought(farm.today.year, _commune));
    if (mounted) setState(() => _drought = found);
  });

  Map<String, Object?>? _slopeOf(String id) {
    final saved = farm.store.local('slope_$id');
    return saved.isEmpty
        ? null
        : (jsonDecode(saved) as Map).cast<String, Object?>();
  }

  Future<void> _loadSlopes() => _run((e) => _slopeError = e, () async {
    for (final p in farm.parcels) {
      final rings = parseOutline(p.outline);
      if (rings.isEmpty || _slopeOf(p.id) != null) continue;
      final found = await parcelSlope(rings);
      if (found == null) continue;
      farm.store.setLocal(
        'slope_${p.id}',
        jsonEncode({
          'mean': found.mean,
          'max': found.max,
          'low': found.low,
          'high': found.high,
        }),
      );
      if (mounted) setState(() {});
    }
  });

  Widget _title(String key) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 6),
    child: Text(
      t(key),
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
    ),
  );

  Widget _error(String? text) => text == null
      ? const SizedBox()
      : Text(
          text,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        );

  String _moment(DateTime d) =>
      '${formatDate(d)} ${d.hour}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final drawn = [
      for (final p in farm.parcels)
        if (p.outline.isNotEmpty) p,
    ];
    final places = _places;
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('outside.title')),
      ),
      body: PageBody(
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (places.isEmpty) Text(t('outside.no_place')),
          _title('outside.warnings'),
          OutlinedButton(
            onPressed: _busy || places.isEmpty ? null : _loadWarnings,
            child: Text(t('outside.check')),
          ),
          _error(_warningError),
          if (_warnings case final list?) ...[
            if (list.isEmpty) Text(t('outside.no_warnings')),
            for (final w in list)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.warning_amber),
                  title: Text(
                    t('outside.warning', {'event': w.event, 'level': w.level}),
                  ),
                  subtitle: Text(
                    '${_moment(w.from)} – ${_moment(w.to)}\n${w.text}',
                  ),
                ),
              ),
          ],
          _title('outside.drought'),
          if (places.length > 1)
            Wrap(
              spacing: 6,
              children: [
                for (final commune in {for (final p in places) p.commune})
                  ChoiceChip(
                    label: Text(
                      farm.parcels
                              .where(
                                (p) =>
                                    territory(p.cadastralId)?.commune ==
                                    commune,
                              )
                              .firstOrNull
                              ?.commune ??
                          commune,
                    ),
                    selected: commune == _commune,
                    onSelected: (_) => setState(() {
                      _commune = commune;
                      _drought = null;
                    }),
                  ),
              ],
            ),
          OutlinedButton(
            onPressed: _busy || _commune.isEmpty ? null : _loadDrought,
            child: Text(t('outside.check')),
          ),
          _error(_droughtError),
          if (_droughtError != null && _commune.isNotEmpty)
            SelectableText('${droughtPage(farm.today.year, _commune)}'),
          if (_drought case final list?) ...[
            if (list.isEmpty) Text(t('outside.no_drought')),
            for (final d in list)
              Text(
                t('outside.drought_line', {
                  'crop': d.crop,
                  'category': d.category,
                  'from': formatDate(
                    periodStart(farm.today.year, d.periods.first),
                  ),
                  'to': formatDate(periodEnd(farm.today.year, d.periods.last)),
                }),
              ),
            Text(
              t('outside.drought_note'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          _title('outside.slopes'),
          OutlinedButton(
            onPressed: _busy || drawn.isEmpty ? null : _loadSlopes,
            child: Text(t('outside.measure')),
          ),
          _error(_slopeError),
          for (final p in drawn)
            if (_slopeOf(p.id) case final s?)
              Text(
                t('outside.slope_line', {
                  'number': p.number,
                  'mean': _tenths(s['mean'] as num),
                  'max': _tenths(s['max'] as num),
                  'drop': _tenths((s['high'] as num) - (s['low'] as num)),
                }),
              ),
          _title('outside.satellite'),
          _Satellite(
            farm: farm,
            parcels: drawn,
            error: _ndviError,
            busy: _busy,
            run: (action) => _run((e) => _ndviError = e, action),
          ),
        ],
      ),
    );
  }
}

/// The plant index of one parcel over its aerial picture. The account is the
/// user's own; the secret stays on this device.
class _Satellite extends StatefulWidget {
  const _Satellite({
    required this.farm,
    required this.parcels,
    required this.error,
    required this.busy,
    required this.run,
  });

  final Farm farm;
  final List<Parcel> parcels;
  final String? error;
  final bool busy;
  final Future<void> Function(Future<void> Function() action) run;

  @override
  State<_Satellite> createState() => _SatelliteState();
}

class _SatelliteState extends State<_Satellite> {
  final _id = TextEditingController(), _secret = TextEditingController();
  static const _security = DeviceSecurity();
  Parcel? _shown;
  Uint8List? _picture;

  Farm get farm => widget.farm;

  Map<String, Object?> get _account {
    final saved = farm.store.local('copernicus');
    return saved.isEmpty
        ? const {}
        : (jsonDecode(saved) as Map).cast<String, Object?>();
  }

  @override
  void dispose() {
    _id.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _keep() async {
    if (_id.text.trim().isEmpty || _secret.text.trim().isEmpty) return;
    final sealed = await _security.seal(
      _secret.text.trim(),
      slot: 'copernicus-${farm.store.device}',
    );
    farm.store.setLocal(
      'copernicus',
      jsonEncode({'id': _id.text.trim(), 'secret': sealed}),
    );
    _secret.clear();
    if (mounted) setState(() {});
  }

  Future<void> _show(Parcel p) => widget.run(() async {
    setState(() {
      _shown = p;
      _picture = null;
    });
    final secret = await _security.open('${_account['secret']}');
    final token = await copernicusToken('${_account['id']}', secret);
    final picture = await ndviPicture(
      parseOutline(p.outline),
      farm.today,
      token,
    );
    if (mounted) setState(() => _picture = picture);
  });

  @override
  Widget build(BuildContext context) {
    final account = _account;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in widget.parcels)
          if (parseOutline(p.outline).firstOrNull case final ring?)
            LinkButton(
              label: t('outside.ndvi_browser', {'number': p.number}),
              url: copernicusBrowser(ring),
            ),
        if (account.isEmpty) ...[
          Text(t('outside.copernicus_help')),
          LinkButton(
            label: t('outside.ndvi_account'),
            url: 'https://dataspace.copernicus.eu',
          ),
          TextField(
            controller: _id,
            decoration: const InputDecoration(labelText: 'Client ID'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _secret,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Client secret'),
          ),
          gap,
          OutlinedButton(onPressed: _keep, child: Text(t('action.save'))),
        ] else ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in widget.parcels)
                ChoiceChip(
                  label: Text(p.number),
                  selected: _shown?.id == p.id,
                  onSelected: widget.busy ? null : (_) => _show(p),
                ),
            ],
          ),
          TextButton(
            onPressed: () {
              farm.store.setLocal('copernicus', '');
              setState(() => _picture = null);
            },
            child: Text(t('outside.forget')),
          ),
        ],
        if (widget.error != null)
          Text(
            widget.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if ((_shown, _picture) case (final p?, final picture?)) ...[
          SizedBox(
            height: 320,
            child: ZoomMap(
              key: ValueKey(p.id),
              fit: parseOutline(p.outline).expand((r) => r).toList(),
              overlay: (view) {
                final all = parseOutline(p.outline).expand((r) => r).toList();
                final lats = all.map((x) => x.lat).toList()..sort();
                final lons = all.map((x) => x.lon).toList()..sort();
                final (l, top) = view.toCanvas((
                  lat: lats.last,
                  lon: lons.first,
                ));
                final (r, bottom) = view.toCanvas((
                  lat: lats.first,
                  lon: lons.last,
                ));
                return Stack(
                  children: [
                    Positioned.fromRect(
                      rect: Rect.fromLTRB(l, top, r, bottom),
                      child: Opacity(
                        opacity: 0.85,
                        child: Image.memory(picture, fit: BoxFit.fill),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          Text(
            t('outside.ndvi_legend'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

/// Copernicus Browser at the middle of a parcel; the layer is chosen there.
String copernicusBrowser(List<GeoPoint> ring) {
  final lat = ring.fold(0.0, (a, p) => a + p.lat) / ring.length;
  final lon = ring.fold(0.0, (a, p) => a + p.lon) / ring.length;
  return 'https://browser.dataspace.copernicus.eu/?zoom=16'
      '&lat=${lat.toStringAsFixed(5)}&lng=${lon.toStringAsFixed(5)}'
      '&datasetId=S2_L2A_CDAS';
}
