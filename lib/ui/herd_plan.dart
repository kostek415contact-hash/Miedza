import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/animals.dart';
import '../domain/herd.dart';
import '../l10n/strings.dart';
import 'animal_card.dart';
import 'animal_pages.dart';
import 'farm_icons.dart';
import 'stage.dart';
import 'widgets.dart';

Future<T?> _push<T>(BuildContext context, Widget page) =>
    Navigator.push<T>(context, MaterialPageRoute<T>(builder: (_) => page));

String animalLabel(Animal a) => a.name.isNotEmpty
    ? a.name
    : '${t('herd.kind.${a.kind.name}')} ${shortTag(a.tag)}';

String speciesIcon(Species s) => switch (s) {
  Species.cattle => 'cow',
  Species.pigs => 'pig',
  Species.sheep => 'sheep',
  Species.goats => 'goat',
};

/// The name a new building gets, by who lives in it.
String buildingKind(Species s) => switch (s) {
  Species.cattle => 'herd.barn',
  Species.pigs => 'herd.piggery',
  Species.sheep => 'herd.sheepfold',
  Species.goats => 'herd.goathouse',
};

String shortTag(String tag) =>
    tag.length > 6 ? tag.substring(tag.length - 4) : tag;

String placeLabel(String place) {
  if (place.isEmpty) return t('herd.place.none');
  final n = int.parse(place.substring(1).split('-').last) + 1;
  if (place.startsWith('p')) return t('herd.place.pen', {'n': n});
  if (place.startsWith('f')) return t('herd.place.crate', {'n': n});
  final row = 'ABCDEF'[int.parse(place.substring(1).split('-').first)];
  return t('herd.place.stall', {'row': row, 'n': n});
}

/// Search without accents, capitals and spaces.
String foldText(String s) {
  const from = 'ąćęłńóśźż', to = 'acelnoszz';
  final out = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = from.indexOf(c);
    if (c.trim().isNotEmpty) out.write(i < 0 ? c : to[i]);
  }
  return out.toString();
}

enum _Filter { all, sick, lost, heat, birth, free }

/// The barns drawn from their places, with the animals standing in them.
class HerdPlanPage extends StatefulWidget {
  const HerdPlanPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<HerdPlanPage> createState() => _HerdPlanPageState();
}

class _HerdPlanPageState extends State<HerdPlanPage> {
  final _query = TextEditingController();
  String _current = '';
  _Filter _filter = _Filter.all;
  String? _moving, _shown;

  /// Animals in a withdrawal period, found once for every build.
  Set<String> _sickNow = const {};

  Farm get farm => widget.farm;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool _matches(Animal a) {
    final q = foldText(_query.text);
    return q.isNotEmpty &&
        (foldText('${a.name} ${t('herd.kind.${a.kind.name}')}').contains(q) ||
            foldText(a.tag).contains(q));
  }

  bool _sick(Animal a) => _sickNow.contains(a.id);

  bool _passes(Animal a) => switch (_filter) {
    _Filter.all => true,
    _Filter.sick => _sick(a),
    _Filter.lost =>
      a.tagState == TagState.lost || a.tagState == TagState.ordered,
    _Filter.heat => breedingPlan(a, farm.today).any(
      (e) =>
          (e.what == 'heat' || e.what == 'return') &&
          !e.date.isAfter(addDays(farm.today, 7)),
    ),
    _Filter.birth => breedingPlan(a, farm.today).any(
      (e) =>
          (e.what == 'calving' || e.what == 'farrow') &&
          !e.date.isAfter(addDays(farm.today, 60)),
    ),
    _Filter.free => false,
  };

  void _say(String key) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t(key))));

  /// The two places in big letters, so a mistake is seen at once.
  Future<bool> _ask(String title, String from, String to, String text) async {
    Widget big(String place) => Flexible(
      child: Text(
        place.isEmpty ? '?' : placeLabel(place),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
      ),
    );
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  big(from),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Icon(Icons.arrow_forward, size: 34),
                  ),
                  big(to),
                ],
              ),
              const SizedBox(height: 12),
              Text(text),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t('action.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t('herd.move.confirm')),
          ),
        ],
      ),
    );
    return yes ?? false;
  }

  /// Moves [a] after it is confirmed; a single place that is taken swaps.
  Future<void> _move(Animal a, Building b, String place) async {
    if (!farm.can('animal')) return setState(() => _moving = null);
    if (a.building == b.id && a.place == place) {
      setState(() => _moving = null);
      return;
    }
    if (a.kind.species != b.species) return _say('herd.move.species');
    if (a.kind.group && !place.startsWith('p')) return _say('herd.move.group');
    final there = [
      for (final x in farm.animals)
        if (x.goneEvent.isEmpty && x.building == b.id && x.place == place) x,
    ];
    final full =
        there.fold(0, (sum, x) => sum + x.count) + a.count > b.capacity(place);
    if (full && place.startsWith('p')) return _say('herd.move.full');
    final other = full ? there.firstOrNull : null;
    String where(String building, String place) => [
      farm.buildings.where((x) => x.id == building).firstOrNull?.name,
      placeLabel(place),
    ].nonNulls.join(', ');
    final yes = await _ask(
      t(other == null ? 'herd.move.title' : 'herd.move.swap'),
      a.place,
      place,
      [
        '${animalLabel(a)} · ${a.tag}',
        t('herd.move.from', {'place': where(a.building, a.place)}),
        t('herd.move.to', {'place': where(b.id, place)}),
        if (other != null)
          t('herd.move.other', {
            'name': animalLabel(other),
            'place': where(a.building, a.place),
          }),
      ].join('\n'),
    );
    if (!mounted) return;
    if (yes && farm.can('animal')) {
      if (other != null) farm.saveAnimal(other.at(a.building, a.place));
      farm.saveAnimal(a.at(b.id, place));
    }
    setState(() => _moving = null);
  }

  /// A free place was chosen first: asks who goes there.
  Future<void> _fill(Building b, String place) async {
    final buildings = farm.buildings;
    final waiting = [
      for (final a in farm.animals)
        if (a.goneEvent.isEmpty &&
            a.kind.species == b.species &&
            (!a.kind.group || place.startsWith('p')) &&
            !buildings.any(
              (x) => x.id == a.building && x.places.contains(a.place),
            ))
          a,
    ];
    if (waiting.isEmpty) return _say('herd.fill.none');
    final chosen = await showModalBottomSheet<Animal>(
      context: context,
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          ListTile(title: Text(t('herd.fill.title'))),
          for (final a in waiting)
            ListTile(
              leading: FarmIcon(speciesIcon(a.kind.species)),
              title: Text(animalLabel(a)),
              subtitle: Text(a.tag),
              onTap: () => Navigator.pop(context, a),
            ),
        ],
      ),
    );
    if (chosen != null && mounted) await _move(chosen, b, place);
  }

  Future<void> _open(Animal a) async {
    final result = await _push<String>(
      context,
      AnimalCardPage(farm: farm, id: a.id),
    );
    if (!mounted || result == null) return;
    setState(() {
      _filter = _Filter.all;
      if (a.building.isNotEmpty) _current = a.building;
      _query.clear();
      _shown = result == 'show' ? a.id : null;
      _moving = result == 'move' ? a.id : null;
    });
  }

  Future<void> _edit(Building? b, Species species) async {
    final id = await _push<String>(
      context,
      BuildingForm(farm: farm, building: b, species: species),
    );
    if (mounted && id != null) setState(() => _current = id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: Text(t('herd.title'))),
      bottomNavigationBar: FormFooter(
        label: farm.can('animal_event') ? t('animal.add') : null,
        onPressed: () => _push<void>(context, AnimalForm(farm: farm)),
      ),
      body: PageBody(children: _content(context)),
    ),
  );

  List<Widget> _content(BuildContext context) {
    final buildings = farm.buildings;
    final all = farm.animals;
    _sickNow = {
      for (final x in farm.treatings)
        if ([
          x.meatUntil,
          x.milkUntil,
        ].any((d) => d != null && !d.isBefore(farm.today)))
          x.animal,
    };
    final b =
        buildings.where((x) => x.id == _current).firstOrNull ??
        buildings.firstOrNull;
    final add = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (widget.farm.can('building'))
          for (final species in Species.values)
            OutlinedButton(
              onPressed: () => _edit(null, species),
              child: Text('+ ${t(buildingKind(species))}'),
            ),
      ],
    );
    if (b == null) {
      return [Text(t('herd.empty')), gap, add];
    }
    final living = [
      for (final a in all)
        if (a.goneEvent.isEmpty) a,
    ];
    bool standsIn(Animal a, Building x) =>
        a.building == x.id && x.places.contains(a.place);
    final here = [
      for (final a in living)
        if (standsIn(a, b)) a,
    ];
    final unplaced = [
      for (final a in living)
        if (a.kind.species == b.species &&
            !buildings.any((x) => standsIn(a, x)))
          a,
    ];
    final hits = living.where(_matches).toList();
    final free = b.places.fold<int>(0, (int sum, p) {
      final left =
          b.capacity(p) -
          here.where((a) => a.place == p).fold<int>(0, (n, a) => n + a.count);
      return left > 0 ? sum + left : sum;
    });
    final visible = [...here, ...unplaced];
    int counted(_Filter f) {
      final kept = _filter;
      _filter = f;
      final n = visible.where(_passes).length;
      _filter = kept;
      return n;
    }

    Widget token(Animal a) => _Token(
      animal: a,
      sick: _sick(a),
      highlighted: a.id == _shown || a.id == _moving || _matches(a),
      dimmed: hits.isNotEmpty
          ? !_matches(a)
          : _filter != _Filter.all && !_passes(a),
      onTap: () {
        final moving = living.where((x) => x.id == _moving).firstOrNull;
        if (moving == null) {
          _open(a);
        } else if (moving.id == a.id) {
          setState(() => _moving = null);
        } else {
          _move(moving, b, a.place);
        }
      },
    );

    Widget place(String id, String label) {
      final inside = [
        for (final a in here)
          if (a.place == id) a,
      ];
      final pen = id.startsWith('p');
      final room =
          inside.fold(0, (n, a) => n + a.count) < b.capacity(id) &&
          (_moving != null || _filter == _Filter.free);
      final colors = Theme.of(context).colorScheme;
      final open = inside.fold(0, (n, a) => n + a.count) < b.capacity(id);
      return DragTarget<String>(
        key: ValueKey('place $id'),
        onAcceptWithDetails: (d) {
          final a = living.where((x) => x.id == d.data).firstOrNull;
          if (a != null) _move(a, b, id);
        },
        builder: (context, over, _) => InkWell(
          borderRadius: BorderRadius.circular(10),
          hoverColor: colors.primary.withValues(alpha: 0.12),
          onTap: () {
            final a = living.where((x) => x.id == _moving).firstOrNull;
            if (a != null) {
              _move(a, b, id);
            } else if (open) {
              _fill(b, id);
            }
          },
          child: Container(
            width: pen ? 164 : 82,
            constraints: const BoxConstraints(minHeight: 96),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: over.isNotEmpty ? colors.secondaryContainer : null,
              border: Border.all(
                color: room ? colors.tertiary : colors.outlineVariant,
                width: room ? 3 : 1.5,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                Text(label, style: Theme.of(context).textTheme.labelSmall),
                if (inside.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Column(
                      children: [
                        Icon(Icons.add, color: colors.onSurfaceVariant),
                        Text(t('herd.free')),
                      ],
                    ),
                  ),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [for (final a in inside) token(a)],
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget section(String title, List<Widget> places) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 6, children: places),
        ],
      ),
    );

    final gone = [
      for (final a in all)
        if (a.goneEvent.isNotEmpty) a,
    ];
    final events = {for (final e in farm.animalEvents) e.id: e};
    final soon = (farm.herdDates..sort((a, b) => a.date.compareTo(b.date)))
        .take(5)
        .toList();

    return [
      TextField(
        controller: _query,
        decoration: InputDecoration(
          labelText: t('herd.search'),
          prefixIcon: const Icon(Icons.search),
        ),
        onChanged: (_) => setState(() {
          _shown = null;
          _filter = _Filter.all;
          // go to the building where the first match stands
          final found = living.where(_matches).toList();
          if (found.isNotEmpty && !found.any((a) => a.building == b.id)) {
            final there = found.where((a) => a.building.isNotEmpty).firstOrNull;
            if (there != null) _current = there.building;
          }
        }),
      ),
      for (final a in hits.take(4))
        Card(
          child: ListTile(
            title: Text('${animalLabel(a)} · ${a.tag}'),
            subtitle: Text(
              [
                buildings.where((x) => x.id == a.building).firstOrNull?.name,
                placeLabel(a.place),
              ].nonNulls.join(' · '),
            ),
            onTap: () => _open(a),
          ),
        ),
      if (_query.text.trim().isNotEmpty && hits.isEmpty)
        Text(t('herd.search.none')),
      gap,
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final x in buildings)
            ChoiceChip(
              label: Text(x.name),
              selected: x.id == b.id,
              onSelected: (_) => setState(() => _current = x.id),
            ),
        ],
      ),
      gap,
      for (final a in here)
        for (final e in breedingPlan(a, farm.today, farm.herdDays(b.species)))
          if ((e.what == 'farrow' || e.what == 'calving') &&
              !e.date.isAfter(addDays(farm.today, 14)))
            Card(
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: ListTile(
                title: Text(
                  '${animalLabel(a)}: ${t('herd.next.${e.what}')} '
                  '${formatDate(e.date)}',
                ),
                trailing: !farm.can('animal')
                    ? null
                    : OutlinedButton(
                        onPressed: () => setState(() => _moving = a.id),
                        child: Text(t('herd.move')),
                      ),
              ),
            ),
      Text(t(_moving == null ? 'herd.tip' : 'herd.tip.moving')),
      gap,
      for (var r = 0; r < b.rows; r++)
        section(t('herd.row', {'row': 'ABCDEF'[r]}), [
          for (var i = 0; i < b.perRow; i++) place('s$r-$i', '${i + 1}'),
        ]),
      if (b.crates > 0)
        section(t('herd.crates'), [
          for (var i = 0; i < b.crates; i++) place('f$i', '${i + 1}'),
        ]),
      if (b.pens > 0)
        section(t('herd.pens'), [
          for (var i = 0; i < b.pens; i++)
            place(
              'p$i',
              '${placeLabel('p$i')} · '
                  '${here.where((a) => a.place == 'p$i').fold(0, (n, a) => n + a.count)}'
                  '/${b.capacity('p$i')}',
            ),
        ]),
      if (unplaced.isNotEmpty)
        section(t('herd.unplaced'), [for (final a in unplaced) token(a)]),
      gap,
      add,
      gap,
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final f in _Filter.values)
            ChoiceChip(
              label: Text(
                '${t('herd.filter.${f.name}')} '
                '${f == _Filter.free ? free : counted(f)}',
              ),
              selected: _filter == f,
              onSelected: (_) => setState(() => _filter = f),
            ),
        ],
      ),
      gap,
      Row(
        children: [
          Expanded(
            child: !(widget.farm.can('building'))
                ? const SizedBox()
                : OutlinedButton(
                    onPressed: () => _edit(b, b.species),
                    child: Text(t('herd.building.edit')),
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: () => _push<void>(
                context,
                AnimalDataForm(farm: farm, species: b.species),
              ),
              child: Text(t('herd.animal.add')),
            ),
          ),
        ],
      ),
      gap,
      if (soon.isNotEmpty) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  t('herd.soon'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                for (final d in soon)
                  Text('${formatDate(d.date)} · ${t(d.key, d.args)}'),
              ],
            ),
          ),
        ),
      ],
      if (gone.isNotEmpty) ...[
        gap,
        Text(t('herd.gone'), style: Theme.of(context).textTheme.titleSmall),
        for (final a in gone)
          if (events[a.goneEvent] case final e?)
            Card(
              child: ListTile(
                title: Text('${animalLabel(a)} · ${a.tag}'),
                subtitle: Text(
                  [
                    '${t('animal.kind.${e.kind.name}')} ${formatDate(e.date)}',
                    if (e.note.isNotEmpty) e.note,
                    e.reported != null
                        ? t('herd.reported')
                        : t('animal.by', {'date': formatDate(e.reportBy!)}),
                  ].join('\n'),
                ),
                trailing: !(widget.farm.mayRemove('animal'))
                    ? null
                    : IconButton(
                        tooltip: t('herd.undo'),
                        icon: const Icon(Icons.undo),
                        onPressed: () async {
                          final yes = await confirm(
                            context,
                            t('herd.undo'),
                            t('herd.undo.question'),
                            t('herd.undo'),
                          );
                          if (yes) farm.returnAnimal(a);
                        },
                      ),
              ),
            ),
      ],
    ];
  }
}

/// One animal on the plan: tap to open, hold to drag.
class _Token extends StatefulWidget {
  const _Token({
    required this.animal,
    required this.sick,
    required this.highlighted,
    required this.dimmed,
    required this.onTap,
  });

  final Animal animal;
  final bool sick, highlighted, dimmed;
  final VoidCallback onTap;

  @override
  State<_Token> createState() => _TokenState();
}

class _TokenState extends State<_Token> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final Animal animal = widget.animal;
    final sick = widget.sick;
    final highlighted = widget.highlighted;
    final dimmed = widget.dimmed;
    final colors = Theme.of(context).colorScheme;
    final lost =
        animal.tagState == TagState.lost || animal.tagState == TagState.ordered;
    final box = Container(
      width: 74,
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
      decoration: BoxDecoration(
        color: sick
            ? colors.errorContainer
            : lost
            ? colors.tertiaryContainer
            : colors.secondaryContainer,
        border: Border.all(
          color: highlighted
              ? colors.tertiary
              : _hover
              ? colors.primary
              : colors.outline,
          width: highlighted
              ? 4
              : _hover
              ? 2
              : 1,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FarmIcon(speciesIcon(animal.kind.species), color: colors.onSurface),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (sick)
                Icon(Icons.medical_services, size: 14, color: colors.error),
              if (lost)
                Icon(Icons.priority_high, size: 14, color: colors.tertiary),
              Flexible(
                child: Text(
                  animal.kind.group
                      ? t('herd.heads', {'count': animal.count})
                      : shortTag(animal.tag),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          Text(
            animal.name.isNotEmpty
                ? animal.name
                : t('herd.kind.${animal.kind.name}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
    // a mouse drags at once; a finger has to hold, so that the page scrolls
    final mouse = switch (defaultTargetPlatform) {
      TargetPlatform.linux ||
      TargetPlatform.windows ||
      TargetPlatform.macOS => true,
      _ => false,
    };
    final child = InkWell(
      key: ValueKey('animal ${animal.id}'),
      mouseCursor: mouse ? SystemMouseCursors.grab : null,
      borderRadius: BorderRadius.circular(10),
      onTap: widget.onTap,
      onHover: (v) => setState(() => _hover = v),
      child: box,
    );
    final feedback = Material(color: Colors.transparent, child: box);
    final left = Opacity(opacity: 0.3, child: box);
    return Opacity(
      opacity: dimmed ? 0.3 : 1,
      child: mouse
          ? Draggable<String>(
              data: animal.id,
              feedback: feedback,
              childWhenDragging: left,
              child: child,
            )
          : LongPressDraggable<String>(
              data: animal.id,
              feedback: feedback,
              childWhenDragging: left,
              child: child,
            ),
    );
  }
}

/// Name and number of places of a building.
class BuildingForm extends StatefulWidget {
  const BuildingForm({
    super.key,
    required this.farm,
    required this.species,
    this.building,
  });

  final Farm farm;
  final Species species;
  final Building? building;

  @override
  State<BuildingForm> createState() => _BuildingFormState();
}

class _BuildingFormState extends State<BuildingForm> {
  Building? get old => widget.building;
  late final bool _cattle = widget.species == Species.cattle;
  late final _name = TextEditingController(
    text: old?.name ?? t(buildingKind(widget.species)),
  );
  late int _rows = old?.rows ?? (_cattle ? 1 : 0);
  late int _perRow = old?.perRow ?? 4;
  late int _crates = old?.crates ?? 0;
  late int _pens = old?.pens ?? 2;
  late int _penSize = old?.penSize ?? (_cattle ? 4 : 10);
  late final Map<int, int> _penSizes = {...?old?.penSizes};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Widget _count(
    String key,
    int value,
    int min,
    int max,
    ValueChanged<int> set,
  ) => ListTile(
    title: Text(t(key)),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.outlined(
          tooltip: t('herd.less'),
          icon: const Icon(Icons.remove),
          onPressed: value > min ? () => setState(() => set(value - 1)) : null,
        ),
        SizedBox(width: 36, child: Text('$value', textAlign: TextAlign.center)),
        IconButton.outlined(
          tooltip: t('herd.more'),
          icon: const Icon(Icons.add),
          onPressed: value < max ? () => setState(() => set(value + 1)) : null,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('herd.building.edit'))),
    body: PageBody(
      children: [
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: t('herd.building.name')),
        ),
        gap,
        if (_cattle) ...[
          _count('herd.building.rows', _rows, 0, 6, (v) => _rows = v),
          _count('herd.building.per_row', _perRow, 1, 40, (v) => _perRow = v),
        ] else if (widget.species == Species.pigs)
          _count('herd.building.crates', _crates, 0, 40, (v) => _crates = v),
        _count('herd.building.pens', _pens, 0, 40, (v) => _pens = v),
        _count('herd.building.pen_size', _penSize, 1, 200, (v) => _penSize = v),
        if (_pens > 0)
          ExpansionTile(
            title: Text(t('herd.building.own_sizes')),
            children: [
              for (var i = 0; i < _pens; i++)
                ListTile(
                  title: Text(placeLabel('p$i')),
                  trailing: SizedBox(
                    width: 90,
                    child: TextFormField(
                      key: ValueKey('pen $i'),
                      initialValue: '${_penSizes[i] ?? ''}',
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      decoration: InputDecoration(hintText: '$_penSize'),
                      onChanged: (v) {
                        final n = int.tryParse(v.trim()) ?? 0;
                        n > 0 ? _penSizes[i] = n : _penSizes.remove(i);
                      },
                    ),
                  ),
                ),
            ],
          ),
        gap,
        if (widget.farm.can('building'))
          FilledButton(
            onPressed: () {
              final name = _name.text.trim();
              final b = Building(
                id: old?.id ?? Store.newId(),
                name: name.isEmpty ? t(buildingKind(widget.species)) : name,
                species: widget.species,
                rows: _rows,
                perRow: _perRow,
                crates: _crates,
                pens: _pens,
                penSize: _penSize,
                penSizes: {
                  for (final e in _penSizes.entries)
                    if (e.key < _pens) e.key: e.value,
                },
              );
              widget.farm.saveBuilding(b);
              Navigator.pop(context, b.id);
            },
            child: Text(t('action.save')),
          ),
        if (old != null) ...[
          gap,
          if (widget.farm.mayRemove('building'))
            OutlinedButton(
              onPressed: () async {
                final yes = await confirm(
                  context,
                  t('action.delete'),
                  t('herd.building.delete'),
                  t('action.delete'),
                );
                if (!yes || !context.mounted) return;
                widget.farm.deleteBuilding(old!.id);
                Navigator.pop(context);
              },
              child: Text(t('action.delete')),
            ),
        ],
      ],
    ),
  );
}
