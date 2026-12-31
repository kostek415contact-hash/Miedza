import 'package:material_ui/material_ui.dart';

import '../../domain/records/autofill.dart';
import '../../data/core/duties.dart';
import '../../data/core/farm.dart';
import '../../data/device/photo_source.dart';
import '../../data/core/store.dart';
import '../../domain/fields/geo.dart';
import '../../domain/fields/models.dart';
import '../../domain/fields/photo.dart';
import '../../domain/records/records_pdf.dart';
import '../../l10n/strings.dart';
import '../records/records_page.dart';
import '../common/widgets.dart';
import 'zoom_map.dart';
import '../common/stage.dart';

/// Points noted in the fields, or with [damage] the damage to report.
class SpotsPage extends StatelessWidget {
  const SpotsPage({super.key, required this.farm, this.damage = false});

  final Farm farm;
  final bool damage;

  String _parcel(String id) =>
      farm.allParcels.where((p) => p.id == id).firstOrNull?.number ?? '?';

  List<Spot> get _list => [
    for (final s in farm.spots)
      if (damageKinds.contains(s.kind) == damage) s,
  ];

  /// The photos of a damage or point carry its id in their note.
  List<FieldPhoto> _photos(Spot s) => [
    for (final p in farm.photos)
      if (p.note.endsWith('#${s.id}')) p,
  ];

  Future<void> _summary(BuildContext context) => savePdf(
    context,
    name: 'miedza-szkody',
    title: t('spot.damage.title'),
    sections: <PdfSection>[
      (
        title: t('spot.damage.title'),
        header: [
          t('print.works.column1'),
          t('duty.folder.parcel'),
          t('spot.pdf.cadastral'),
          t('spot.pdf.kind'),
          'ha',
          t('duty.folder.note'),
          'GPS',
        ],
        rows: [
          for (final s in _list)
            [
              formatDate(s.date),
              _parcel(s.parcelId),
              farm.allParcels
                      .where((p) => p.id == s.parcelId)
                      .firstOrNull
                      ?.cadastralId ??
                  '',
              t('spot.kind.${s.kind}'),
              s.area > 0 ? formatHectares(s.area) : '',
              s.note,
              [
                if (s.lat != null)
                  '${s.lat!.toStringAsFixed(5)}, ${s.lon!.toStringAsFixed(5)}',
                for (final p in _photos(s))
                  if (p.lat != null)
                    '${t('spot.pdf.photo')} ${p.lat!.toStringAsFixed(5)}, '
                        '${p.lon!.toStringAsFixed(5)}',
              ].join('; '),
            ],
        ],
      ),
    ],
  );

  void _open(BuildContext context, [Spot? old]) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => SpotForm(farm: farm, damage: damage, old: old),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final done = farm.doneDuties;
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t(damage ? 'spot.damage' : 'spot.title')),
        ),
        body: PageBody(
          children: [
            if (damage) Text(t('spot.damage.rules')),
            gap,
            FilledButton.icon(
              icon: const Icon(Icons.add_location_alt_outlined),
              label: Text(t(damage ? 'spot.damage.add' : 'spot.add')),
              onPressed: farm.parcels.isEmpty ? null : () => _open(context),
            ),
            if (damage && _list.isNotEmpty)
              OutlinedButton.icon(
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: Text(t('spot.damage.pdf')),
                onPressed: () => _summary(context),
              ),
            for (final s in _list)
              Card(
                child: ListTile(
                  title: Text(
                    '${t('spot.kind.${s.kind}')} · '
                    '${t('parcel.title', {'number': _parcel(s.parcelId)})}',
                  ),
                  subtitle: Text(
                    [
                      formatDate(s.date),
                      if (s.area > 0) '${formatHectares(s.area)} ha',
                      if (s.note.isNotEmpty) s.note,
                      if (_photos(s).isNotEmpty)
                        t('spot.photos', {'count': _photos(s).length}),
                    ].join(' · '),
                  ),
                  onTap: () => _open(context, s),
                  trailing: damage
                      ? Checkbox(
                          value: done.contains('damage-${s.id}'),
                          semanticLabel: t('spot.reported'),
                          onChanged: (v) => farm.setDone('damage-${s.id}', v!),
                        )
                      : IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: t('action.delete'),
                          onPressed: () async {
                            final yes = await confirm(
                              context,
                              t('action.delete'),
                              t('spot.kind.${s.kind}'),
                              t('action.delete'),
                            );
                            if (yes) farm.deletePreset(s.id);
                          },
                        ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class SpotForm extends StatefulWidget {
  const SpotForm({
    super.key,
    required this.farm,
    required this.damage,
    this.old,
  });

  final Farm farm;
  final bool damage;
  final Spot? old;

  @override
  State<SpotForm> createState() => _SpotState();
}

class _SpotState extends State<SpotForm> {
  Farm get farm => widget.farm;

  late final _id = widget.old?.id ?? Store.newId();
  late var _kind =
      widget.old?.kind ?? (widget.damage ? damageKinds : spotKinds).first;
  late var _parcel = widget.old?.parcelId ?? farm.parcels.first.id;
  late var _date = widget.old?.date ?? farm.today;
  late GeoPoint? _point = widget.old?.lat == null
      ? null
      : (lat: widget.old!.lat!, lon: widget.old!.lon!);
  late final _note = TextEditingController(text: widget.old?.note);
  late final _area = TextEditingController(
    text: (widget.old?.area ?? 0) > 0 ? formatHectares(widget.old!.area) : '',
  );
  var _added = 0;

  @override
  void dispose() {
    _note.dispose();
    _area.dispose();
    super.dispose();
  }

  Future<void> _photo() async {
    final shot = await (hasCamera ? takePhoto() : pickPhoto());
    if (shot == null || !mounted) return;
    farm.addPhoto(
      FieldPhoto(
        id: Store.newId(),
        date: shot.date ?? farm.today,
        parcelId: _parcel,
        lat: shot.place?.lat,
        lon: shot.place?.lon,
        note: '${t('spot.kind.$_kind')} #$_id',
      ),
      shot.bytes,
    );
    setState(() => _added++);
  }

  void _save() {
    farm.saveSpot((
      id: _id,
      kind: _kind,
      date: _date,
      parcelId: _parcel,
      area: parseHectares(_area.text) ?? 0,
      lat: _point?.lat,
      lon: _point?.lon,
      note: _note.text.trim(),
    ));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final rings = parseOutline(
      farm.allParcels.where((p) => p.id == _parcel).firstOrNull?.outline ?? '',
    );
    final kinds = widget.damage ? damageKinds : spotKinds;
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t(widget.damage ? 'spot.damage.add' : 'spot.add')),
      ),
      body: PageBody(
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final k in kinds)
                ChoiceChip(
                  label: Text(t('spot.kind.$k')),
                  selected: k == _kind,
                  onSelected: (_) => setState(() => _kind = k),
                ),
            ],
          ),
          gap,
          Wrap(
            spacing: 6,
            children: [
              for (final p in farm.parcels)
                ChoiceChip(
                  label: Text(p.number),
                  selected: p.id == _parcel,
                  onSelected: (_) => setState(() {
                    _parcel = p.id;
                    _point = null;
                  }),
                ),
            ],
          ),
          if (rings.isNotEmpty) ...[
            gap,
            Text(t('spot.tap')),
            SizedBox(
              height: 260,
              child: ZoomMap(
                key: ValueKey(_parcel),
                fit: rings.expand((r) => r).toList(),
                onTap: (at, view) =>
                    setState(() => _point = view.fromCanvas(at.dx, at.dy)),
                overlay: (view) =>
                    CustomPaint(painter: _SpotPainter(view, rings, _point)),
              ),
            ),
          ],
          gap,
          DateField(
            label: t('print.works.column1'),
            value: _date,
            clearable: false,
            onChanged: (d) => setState(() => _date = d!),
          ),
          if (widget.damage)
            TextField(
              controller: _area,
              keyboardType: decimalKeyboard,
              inputFormatters: decimalInput,
              decoration: InputDecoration(labelText: t('spot.area')),
            ),
          SuggestField(
            controller: _note,
            label: t('duty.folder.note'),
            options: suggestions([
              for (final s in farm.spots)
                if (s.kind == _kind) s.note,
            ]),
          ),
          gap,
          OutlinedButton.icon(
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(
              _added == 0 ? t('spot.photo') : '${t('spot.photo')} (+$_added)',
            ),
            onPressed: _photo,
          ),
          FilledButton(onPressed: _save, child: Text(t('action.save'))),
        ],
      ),
    );
  }
}

class _SpotPainter extends CustomPainter {
  _SpotPainter(this.view, this.rings, this.point);

  final MapView view;
  final List<List<GeoPoint>> rings;
  final GeoPoint? point;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white;
    for (final ring in rings) {
      final path = Path()
        ..addPolygon([
          for (final p in ring)
            Offset(view.toCanvas(p).$1, view.toCanvas(p).$2),
        ], true);
      canvas.drawPath(path, line);
    }
    if (point case final p?) {
      final (x, y) = view.toCanvas(p);
      canvas
        ..drawCircle(Offset(x, y), 9, Paint()..color = Colors.white)
        ..drawCircle(Offset(x, y), 6, Paint()..color = Colors.red);
    }
  }

  @override
  bool shouldRepaint(_SpotPainter old) => true;
}
