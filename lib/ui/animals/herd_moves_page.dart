import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/core/store.dart';
import '../../domain/animals/herd.dart';
import '../../domain/records/preset.dart';
import '../../l10n/strings.dart';
import '../common/farm_icons.dart';
import 'herd_plan.dart';
import '../common/widgets.dart';
import '../common/stage.dart';
import '../common/kit.dart';

/// The owners of the herds which stand in the same buildings.
class OwnersPage extends StatelessWidget {
  const OwnersPage({super.key, required this.farm});

  final Farm farm;

  Future<void> _edit(BuildContext context, [Preset? old]) async {
    var name = old?.name ?? '';
    var number = old?.data['number'] as String? ?? '';
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(t('owner.add')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: t('owner.name')),
              onChanged: (v) => name = v,
            ),
            TextFormField(
              initialValue: number,
              decoration: InputDecoration(labelText: t('owner.number')),
              onChanged: (v) => number = v,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t('action.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t('action.save')),
          ),
        ],
      ),
    );
    if (yes != true || name.trim().isEmpty) return;
    farm.savePreset(
      Preset(
        id: old?.id ?? Store.newId(),
        form: 'herd_owner',
        name: name.trim(),
        data: {'number': number.trim()},
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final heads = <String, int>{};
      for (final a in farm.animals) {
        if (a.goneEvent.isNotEmpty) continue;
        heads[a.owner] = (heads[a.owner] ?? 0) + a.count;
      }
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('owner.title')),
        ),
        body: PageBody(
          children: [
            Explain(children: [Text(t('owner.about'))]),
            gap,
            Card(
              child: ListTile(
                title: Text(t('owner.mine')),
                trailing: Text(t('animal.heads', {'count': heads[''] ?? 0})),
              ),
            ),
            for (final o in farm.presets('herd_owner'))
              Card(
                child: ListTile(
                  title: Text(o.name),
                  subtitle: Text(
                    [
                      if ('${o.data['number'] ?? ''}'.isNotEmpty)
                        '${o.data['number']}',
                      t('animal.heads', {'count': heads[o.id] ?? 0}),
                    ].join(' · '),
                  ),
                  onTap: farm.can('preset') ? () => _edit(context, o) : null,
                  // an owner with animals cannot be removed
                  trailing: farm.mayRemove('preset') && (heads[o.id] ?? 0) == 0
                      ? IconButton(
                          tooltip: t('action.delete'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => farm.deletePreset(o.id),
                        )
                      : null,
                ),
              ),
            if (farm.can('preset'))
              FilledButton.icon(
                icon: const Icon(Icons.add),
                label: Text(t('owner.add')),
                onPressed: () => _edit(context),
              ),
          ],
        ),
      );
    },
  );
}

/// The building and the place in words.
String whereIs(Farm farm, String building, String place) => [
  farm.buildings.where((b) => b.id == building).firstOrNull?.name,
  if (place.isNotEmpty) placeLabel(place),
].nonNulls.join(', ');

/// The planned move has happened; says why not when the place cannot take it.
void finishMove(BuildContext context, Farm farm, Animal a) {
  final b = farm.buildings.where((x) => x.id == a.toBuilding).firstOrNull;
  final problem = b == null ? 'moves.gone' : farm.moveProblem(a, b, a.toPlace);
  if (problem != null) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t(problem))));
    return;
  }
  farm.saveAnimal(
    a.change({
      'building': a.toBuilding,
      'place': a.toPlace,
      'to_building': '',
      'to_place': '',
    }),
  );
}

/// Which animal is to go to which place.
class MovesPage extends StatefulWidget {
  const MovesPage({super.key, required this.farm, this.animal});

  final Farm farm;

  /// Chosen already, when the page is opened from a card.
  final String? animal;

  @override
  State<MovesPage> createState() => _MovesState();
}

class _MovesState extends State<MovesPage> {
  late String? _animal = widget.animal;
  String? _building, _place;

  Farm get farm => widget.farm;

  void _plan(Animal a) {
    farm.saveAnimal(a.change({'to_building': _building, 'to_place': _place}));
    setState(() {
      _animal = null;
      _building = null;
      _place = null;
    });
  }

  static Widget _marked(bool first, Widget card) =>
      first ? TourMark('movelist.list', child: card) : card;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final here = [
        for (final a in farm.animals)
          if (a.goneEvent.isEmpty) a,
      ];
      final planned = [
        for (final a in here)
          if (a.toBuilding.isNotEmpty) a,
      ];
      final chosen = here.where((a) => a.id == _animal).firstOrNull;
      final fitting = [
        for (final b in farm.buildings)
          if (b.species == chosen?.kind.species) b,
      ];
      final building = fitting.where((b) => b.id == _building).firstOrNull;
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('moves.title')),
        ),
        body: PageBody(
          children: [
            if (planned.isEmpty)
              TourMark('movelist.list', child: Text(t('moves.none'))),
            for (final a in planned)
              _marked(
                a == planned.first,
                Card(
                  child: ListTile(
                    leading: FarmIcon(kindIcon(a.kind)),
                    title: Text('${animalLabel(a)} · ${a.tag}'),
                    subtitle: Text(
                      '${a.building.isEmpty ? t('herd.place.none') : whereIs(farm, a.building, a.place)}'
                      ' → ${whereIs(farm, a.toBuilding, a.toPlace)}',
                    ),
                    trailing: !farm.can('animal')
                        ? null
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: t('moves.done'),
                                icon: const Icon(Icons.check),
                                onPressed: () => finishMove(context, farm, a),
                              ),
                              IconButton(
                                tooltip: t('action.delete'),
                                icon: const Icon(Icons.close),
                                onPressed: () => farm.saveAnimal(
                                  a.change({'to_building': '', 'to_place': ''}),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            if (farm.can('animal')) ...[
              gap,
              Text(
                t('moves.plan'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              TourMark(
                'movelist.form',
                child: DropdownButtonFormField<String>(
                  key: ValueKey('animal$_animal'),
                  initialValue: chosen?.id,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: t('moves.animal')),
                  items: [
                    for (final a in here)
                      DropdownMenuItem(
                        value: a.id,
                        child: Text('${animalLabel(a)} · ${a.tag}'),
                      ),
                  ],
                  onChanged: (v) => setState(() {
                    _animal = v;
                    _building = null;
                    _place = null;
                  }),
                ),
              ),
              DropdownButtonFormField<String>(
                key: ValueKey('building$_animal$_building'),
                initialValue: building?.id,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: t('herd.field.building'),
                ),
                items: [
                  for (final b in fitting)
                    DropdownMenuItem(value: b.id, child: Text(b.name)),
                ],
                onChanged: (v) => setState(() {
                  _building = v;
                  _place = null;
                }),
              ),
              DropdownButtonFormField<String>(
                key: ValueKey('place$_building$_place'),
                initialValue: _place,
                isExpanded: true,
                decoration: InputDecoration(labelText: t('herd.field.place')),
                items: [
                  for (final id in building?.places ?? const <String>[])
                    if (chosen != null &&
                        (!chosen.kind.group || id.startsWith('p')))
                      DropdownMenuItem(value: id, child: Text(placeLabel(id))),
                ],
                onChanged: (v) => setState(() => _place = v),
              ),
              gap,
              FilledButton(
                onPressed: chosen != null && building != null && _place != null
                    ? () => _plan(chosen)
                    : null,
                child: Text(t('moves.add')),
              ),
            ],
          ],
        ),
      );
    },
  );
}
