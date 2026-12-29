import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/photo_source.dart';
import '../data/store.dart';
import '../domain/geo.dart';
import '../domain/photo.dart';
import '../l10n/strings.dart';
import 'widgets.dart';
import '../domain/autofill.dart';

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

/// All photos, or those of one parcel.
class PhotosPage extends StatelessWidget {
  const PhotosPage({super.key, required this.farm, this.parcelId});

  final Farm farm;
  final String? parcelId;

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
      final photos = [
        for (final x in farm.photos)
          if (parcelId == null || x.parcelId == parcelId) x,
      ];
      return Scaffold(
        appBar: AppBar(title: Text(t('photo.title'))),
        body: PageBody(
          children: [
            if (hasCamera) ...[
              if (farm.can('photo'))
                FilledButton.icon(
                  onPressed: () => _add(context, takePhoto),
                  icon: const Icon(Icons.photo_camera),
                  label: Text(t('photo.take')),
                ),
              gap,
            ],
            if (farm.can('photo'))
              OutlinedButton.icon(
                onPressed: () => _add(context, pickPhoto),
                icon: const Icon(Icons.folder_open),
                label: Text(t('photo.pick')),
              ),
            gap,
            Text(t('photo.not_arimr')),
            gap,
            if (photos.isEmpty)
              Text(t('photo.empty'), textAlign: TextAlign.center),
            for (final x in photos)
              Card(
                child: ListTile(
                  leading: SizedBox.square(
                    dimension: 56,
                    child: photoImage(farm, x, width: 160),
                  ),
                  title: Text(
                    [
                      formatDate(x.date),
                      if (numbers[x.parcelId] case final number?)
                        t('parcel.title', {'number': number}),
                    ].join(' · '),
                  ),
                  subtitle: Text(
                    x.note.isNotEmpty
                        ? x.note
                        : t(x.lat == null ? 'photo.no_place' : 'photo.placed'),
                  ),
                  onTap: () => openPhoto(context, farm, x),
                ),
              ),
          ],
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
    appBar: AppBar(title: Text(formatDate(x.date))),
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
