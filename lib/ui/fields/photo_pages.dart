import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/device/photo_source.dart';
import '../../data/core/store.dart';
import '../../domain/records/autofill.dart';
import '../../domain/fields/geo.dart';
import '../../domain/fields/photo.dart';
import '../../l10n/strings.dart';
import '../records/notes_page.dart';
import '../common/stage.dart';
import '../common/widgets.dart';
import '../common/mock.dart';
import '../home/add_sheet.dart';

/// The parcel whose border holds [place], if any.
String parcelAt(Farm farm, GeoPoint? place) {
  if (place == null) return '';
  for (final p in farm.parcels) {
    if (insideOutline(place, parseOutline(p.outline))) return p.id;
  }
  return '';
}

Widget photoImage(Farm farm, FieldPhoto x, {int? width}) {
  final file = farm.photoFile(x);
  if (file == null || !file.existsSync()) {
    return const Center(child: Icon(Icons.cloud_download_outlined, size: 40));
  }
  return Image.file(
    file,
    cacheWidth: width,
    fit: BoxFit.cover,
    errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
  );
}

void openPhoto(BuildContext context, Farm farm, FieldPhoto photo) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PhotoForm(farm: farm, photo: photo),
      ),
    );

/// Photos and notes, or the photos of one parcel.
class PhotosPage extends StatefulWidget {
  const PhotosPage({super.key, required this.farm, this.parcelId});

  final Farm farm;
  final String? parcelId;

  @override
  State<PhotosPage> createState() => _PhotosState();
}

class _PhotosState extends State<PhotosPage> {
  Farm get farm => widget.farm;
  String? get parcelId => widget.parcelId;

  /// The crop whose entries are shown; empty for all.
  var _crop = '';

  Future<void> _add(
    BuildContext context,
    Future<Shot?> Function() source,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final shot = await source();
      if (shot == null) return;
      final at = parcelAt(farm, shot.place);
      final photo = FieldPhoto(
        id: Store.newId(),
        date: shot.date ?? farm.today,
        parcelId: at.isEmpty ? parcelId ?? '' : at,
        lat: shot.place?.lat,
        lon: shot.place?.lon,
      );
      farm.addPhoto(photo, shot.bytes);
      if (context.mounted) openPhoto(context, farm, photo);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t('photo.error'))));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final numbers = {for (final p in farm.allParcels) p.id: p.number};
      // the notes belong to crops, so a page of one parcel shows photos only
      final withNotes = parcelId == null && farm.sees('note');
      final withPhotos = farm.sees('photo');
      final crops = [
        if (parcelId == null)
          for (final c in farm.crops)
            if (c.season == farm.season && !c.ended) c,
      ];
      final chosen = crops.where((c) => c.id == _crop).firstOrNull;
      final photos = [
        for (final x in farm.photos)
          if (withPhotos &&
              (parcelId == null || x.parcelId == parcelId) &&
              (chosen == null || chosen.areaOn(x.parcelId) > 0))
            x,
      ];
      final notes = [
        for (final n in farm.notes)
          if (withNotes && (chosen == null || n.cropId == chosen.id)) n,
      ];
      final names = {for (final c in farm.crops) c.id: c.name};
      final canPhoto = farm.can('photo');
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t(parcelId == null ? 'fieldnotes.title' : 'photo.title')),
        ),
        body: PageBody(
          children: [
            if (crops.length > 1) ...[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text(t('journal.all')),
                    selected: chosen == null,
                    onSelected: (_) => setState(() => _crop = ''),
                  ),
                  for (final c in crops)
                    ChoiceChip(
                      label: Text('${c.plotLabel} ${c.name}'.trim()),
                      selected: c.id == _crop,
                      onSelected: (on) =>
                          setState(() => _crop = on ? c.id : ''),
                    ),
                ],
              ),
              gap,
            ],
            if (photos.isEmpty && notes.isEmpty) ...[
              Text(
                t(withNotes ? 'fieldnotes.empty' : 'photo.empty'),
                textAlign: TextAlign.center,
              ),
              gap,
            ],
            for (final n in notes)
              InfoCard(
                leading: Icon(n.audio.isEmpty ? Icons.notes : Icons.mic),
                title: n.text.isEmpty ? t('note.recording') : n.text,
                sub: [formatDate(n.date), ?names[n.cropId]].join(' · '),
                trailing: '›',
                onTap: () => openNote(context, farm, n),
              ),
            for (final x in photos)
              InfoCard(
                leading: SizedBox.square(
                  dimension: 56,
                  child: photoImage(farm, x, width: 160),
                ),
                title: [
                  formatDate(x.date),
                  if (numbers[x.parcelId] case final number?)
                    t('parcel.title', {'number': number}),
                ].join(' · '),
                sub: x.note.isNotEmpty
                    ? x.note
                    : t(x.lat == null ? 'photo.no_place' : 'photo.placed'),
                trailing: '›',
                onTap: () => openPhoto(context, farm, x),
              ),
            gap,
            Pairs(
              columns: canPhoto && hasCamera ? 2 : 1,
              children: [
                if (canPhoto && hasCamera)
                  MenuTile(
                    icon: Icons.photo_camera_outlined,
                    label: t('photo.take'),
                    onTap: () => _add(context, takePhoto),
                  ),
                if (withNotes && farm.can('note'))
                  MenuTile(
                    icon: Icons.mic,
                    label: t('note.add'),
                    onTap: () => openNote(context, farm),
                  ),
              ],
            ),
            gap,
            if (withPhotos) Text(t('photo.not_arimr')),
          ],
        ),
        bottomNavigationBar: FormFooter(
          label: canPhoto ? t('photo.pick') : null,
          onPressed: () => _add(context, pickPhoto),
        ),
      );
    },
  );
}

class PhotoForm extends StatefulWidget {
  const PhotoForm({super.key, required this.farm, required this.photo});

  final Farm farm;
  final FieldPhoto photo;

  @override
  State<PhotoForm> createState() => _PhotoFormState();
}

class _PhotoFormState extends State<PhotoForm> {
  late final x = widget.photo;
  late String _parcel = widget.farm.parcels.any((p) => p.id == x.parcelId)
      ? x.parcelId
      : '';
  late final _note = TextEditingController(text: x.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final yes = await confirm(
      context,
      t('action.delete'),
      t('photo.confirm_delete'),
      t('action.delete'),
    );
    if (!yes || !mounted) return;
    widget.farm.deletePhoto(x);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const FormFooter(),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(formatDate(x.date)),
    ),
    body: PageBody(
      children: [
        SizedBox(
          height: 320,
          child: InteractiveViewer(child: photoImage(widget.farm, x)),
        ),
        gap,
        Text(
          x.lat == null
              ? t('photo.no_place')
              : '${x.lat!.toStringAsFixed(6)}, ${x.lon!.toStringAsFixed(6)}',
        ),
        gap,
        DropdownButtonFormField<String>(
          initialValue: _parcel,
          isExpanded: true,
          decoration: InputDecoration(labelText: t('log.parcel')),
          items: [
            DropdownMenuItem(value: '', child: Text(t('photo.no_parcel'))),
            for (final p in widget.farm.parcels)
              DropdownMenuItem(value: p.id, child: Text(p.number)),
          ],
          onChanged: (v) => _parcel = v!,
        ),
        gap,
        SuggestField(
          controller: _note,
          label: t('photo.note'),
          options: [
            ...suggestions(widget.farm.photos.map((p) => p.note)),
            for (var i = 1; i <= 7; i++) t('suggest.photo.$i'),
          ],
        ),
        gap,
        if (widget.farm.can('photo'))
          FilledButton(
            onPressed: () {
              widget.farm.savePhoto(
                FieldPhoto(
                  id: x.id,
                  date: x.date,
                  parcelId: _parcel,
                  lat: x.lat,
                  lon: x.lon,
                  note: _note.text.trim(),
                ),
              );
              Navigator.pop(context);
            },
            child: Text(t('action.save')),
          ),
        gap,
        if (widget.farm.mayRemove('photo'))
          OutlinedButton(onPressed: _delete, child: Text(t('action.delete'))),
      ],
    ),
  );
}
