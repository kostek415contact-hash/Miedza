import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../domain/records/field_work.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';
import '../animals/animal_pages.dart';
import '../money/document_form.dart';
import '../fields/end_crop_page.dart';
import '../common/farm_icons.dart';
import '../records/fertilisation_form.dart';
import '../records/notes_page.dart';
import '../fields/photo_pages.dart';
import '../records/treatment_form.dart';
import '../records/work_pages.dart';
import '../common/mock.dart';
import '../common/stage.dart';
import '../common/widgets.dart';
import '../common/kit.dart';

const workIcons = {
  WorkKind.ploughing: 'plow',
  WorkKind.cultivation: 'harrow',
  WorkKind.sowing: 'seed',
  WorkKind.harrowing: 'harrow',
  WorkKind.rolling: 'roller',
  WorkKind.weeding: 'weed',
  WorkKind.mowing: 'mower',
  WorkKind.irrigation: 'water',
  WorkKind.harvest: 'harvest',
  WorkKind.other: 'other',
};

/// "What did you do?": every kind of entry one tap away.
/// The kind of record an entry of the sheet writes.
String _kind(Object value) => switch (value) {
  'spray' || 'spray_again' => 'treatment',
  'fertilisation' || 'fertilisation_again' => 'fertilisation',
  'animal' => 'animal_event',
  'photo' => 'photo',
  'paper' => 'document',
  'note' => 'note',
  _ => 'work',
};

/// A harvest also closes the crop.
bool _allowed(Farm farm, Object value) =>
    farm.can(_kind(value)) && (value != WorkKind.harvest || farm.can('crop'));

bool canAddAnything(Farm farm) => [
  'spray',
  'fertilisation',
  'animal',
  'photo',
  'paper',
  'note',
  WorkKind.other,
].any((v) => _allowed(farm, v));

Future<void> showAddSheet(BuildContext context, Farm farm) async {
  final choice = await Navigator.push<Object>(
    context,
    MaterialPageRoute<Object>(builder: (context) => _AddPage(farm)),
  );
  if (choice == null || !context.mounted) return;
  await openEntry(context, farm, choice);
}

/// Whether this account may add such an entry.
bool mayEnter(Farm farm, Object choice) => _allowed(farm, choice);

/// The form of one kind of entry: a [WorkKind] or a name from the list below.
Future<void> openEntry(BuildContext context, Farm farm, Object choice) async {
  void open(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  switch (choice) {
    case 'spray_again':
      final last = farm.treatments.firstOrNull;
      if (last == null) return;
      open(
        TreatmentForm(
          farm: farm,
          copyOf: last,
          cropId: _growing(farm).any((c) => c.id == last.cropId)
              ? last.cropId
              : null,
        ),
      );
    case 'fertilisation_again':
      final last = farm.fertilisations.firstOrNull;
      if (last == null) return;
      open(
        FertilisationForm(
          farm: farm,
          name: last.name,
          dose: last.dose,
          cropId: _growing(farm).any((c) => c.id == last.cropId)
              ? last.cropId
              : null,
        ),
      );
    case 'spray':
      open(TreatmentForm(farm: farm));
    case 'fertilisation':
      open(FertilisationForm(farm: farm));
    case 'animal':
      open(AnimalForm(farm: farm));
    case 'photo':
      open(PhotosPage(farm: farm));
    case 'paper':
      open(DocumentForm(farm: farm));
    case 'note':
      open(NoteForm(farm: farm));
    case WorkKind.harvest:
      final crop = await _pickCrop(context, farm);
      if (crop == null || !context.mounted) return;
      open(EndCropPage(farm: farm, crop: crop));
    case final WorkKind kind:
      if (_growing(farm).isEmpty) return _noCrops(context);
      open(WorkForm(farm: farm, kind: kind));
  }
}

List<Crop> _growing(Farm farm) => [
  for (final c in farm.crops)
    if (c.season == farm.season && !c.ended) c,
];

void _noCrops(BuildContext context) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t('add.no_crops'))));

/// The crop that was harvested; not asked when there is only one.
Future<Crop?> _pickCrop(BuildContext context, Farm farm) async {
  final crops = _growing(farm);
  if (crops.isEmpty) {
    _noCrops(context);
    return null;
  }
  if (crops.length == 1) return crops.single;
  final numbers = {for (final p in farm.allParcels) p.id: p.number};
  return showDialog<Crop>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(t('add.which_crop')),
      children: [
        for (final c in crops)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, c),
            child: Text(
              '${c.name} · ${c.parts.map((p) => numbers[p.parcelId] ?? '?').join(', ')}',
            ),
          ),
      ],
    ),
  );
}

class _AddPage extends StatelessWidget {
  const _AddPage(this.farm);

  final Farm farm;

  @override
  Widget build(BuildContext context) {
    Widget grid(List<(Object, Object, String)> items) => TileGrid(
      children: [
        for (final (value, icon, label) in items)
          if (_allowed(farm, value))
            MenuTile(
              icon: icon,
              label: label,
              onTap: () => Navigator.pop(context, value),
            ),
      ],
    );
    (Object, Object, String) work(WorkKind k) =>
        (k, workIcons[k]!, t('work.kind.${k.name}'));
    const main = [WorkKind.sowing, WorkKind.ploughing, WorkKind.harvest];
    final spray = farm.treatments.firstOrNull;
    final fed = farm.fertilisations.firstOrNull;
    final again = [
      if (spray != null)
        (
          'spray_again',
          t('add.again_spray', {
            'what': spray.products.map((p) => p.name).join(', '),
          }),
        ),
      if (fed != null)
        (
          'fertilisation_again',
          t('add.again_fert', {'what': '${fed.name} ${fed.dose}'}),
        ),
    ];
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('add.title')),
      ),
      bottomNavigationBar: const FormFooter(),
      body: PageBody(
        children: [
          for (final (value, label) in again)
            if (_allowed(farm, value))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.replay),
                  label: Text(label),
                  onPressed: () => Navigator.pop(context, value),
                ),
              ),
          Head(t('add.in_field')),
          grid([
            work(WorkKind.sowing),
            ('fertilisation', 'spread', t('work.fertilisation')),
            ('spray', 'spray', t('work.spray')),
            work(WorkKind.ploughing),
            work(WorkKind.harvest),
            (WorkKind.other, 'other', t('add.other_work')),
          ]),
          Head(t('add.in_barn')),
          grid([('animal', 'cow', t('add.animal'))]),
          Head(t('add.rest')),
          grid([
            ('paper', Icons.receipt_long, t('add.paper')),
            ('note', Icons.mic_none, t('add.note')),
            ('photo', 'cam', t('add.photo')),
          ]),
          Fold(
            title: t('add.more_work'),
            children: [
              grid([
                for (final k in WorkKind.values)
                  if (k != WorkKind.other && !main.contains(k)) work(k),
              ]),
            ],
          ),
        ],
      ),
    );
  }
}

/// Two tiles in a row, more on a wide screen.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = (box.maxWidth / 170).floor().clamp(2, 6);
      final width = (box.maxWidth - 10 * (columns - 1)) / columns - 0.1;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

class MenuTile extends StatelessWidget {
  const MenuTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  /// A [FarmIcon] name or a Material [IconData].
  final Object icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 80),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Wiggle(
                  child: switch (icon) {
                    final IconData data => Icon(data, size: 30, color: color),
                    final name => FarmIcon(
                      name as String,
                      size: 32,
                      color: color,
                    ),
                  },
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
