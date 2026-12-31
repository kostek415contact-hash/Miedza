import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/animals.dart';
import '../domain/herd.dart';
import '../l10n/strings.dart';
import 'animal_card.dart';
import 'animal_pages.dart';
import 'reports_page.dart';
import 'farm_icons.dart';
import 'herd_moves_page.dart';
import 'stage.dart';
import 'widgets.dart';
import 'kit.dart';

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

String kindIcon(HerdKind kind) => switch (kind) {
  HerdKind.cow => 'cow',
  HerdKind.heifer => 'heifer',
  HerdKind.bull => 'bull',
  HerdKind.calf => 'calf',
  HerdKind.sow || HerdKind.gilt => 'pig',
  HerdKind.boar => 'boar',
  HerdKind.fatteners || HerdKind.weaners => 'piglet',
  HerdKind.ewe => 'sheep',
  HerdKind.ram => 'ram',
  HerdKind.lamb => 'lamb',
  HerdKind.nanny => 'goat',
  HerdKind.buck => 'buck',
  HerdKind.kid => 'kid',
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
        (foldText(
              '${a.name} ${t('herd.kind.${a.kind.name}')} ${farm.ownerName(a.owner)}',
            ).contains(q) ||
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
              leading: FarmIcon(kindIcon(a.kind)),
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
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('nav.barn')),
        actions: [const TourButton('barn'), _menu(context)],
      ),
      bottomNavigationBar: _footer(context),
      body: PageBody(children: _content(context)),
    ),
  );

  /// Everything that is not the daily look at the barn.
  Widget _menu(BuildContext context) {
    final building =
        farm.buildings.where((x) => x.id == _current).firstOrNull ??
        farm.buildings.firstOrNull;
    final species = building?.species ?? Species.cattle;
    final waiting = waitingReports(farm).length;
    return PopupMenuButton<VoidCallback>(
      tooltip: t('herd.menu'),
      icon: const Icon(Icons.more_vert, size: 30),
      onSelected: (run) => run(),
      itemBuilder: (_) => [
        for (final (label, run) in <(String, VoidCallback)>[
          (
            t('herd.animal.add'),
            () => _push<void>(
              context,
              AnimalDataForm(farm: farm, species: species),
            ),
          ),
          if (farm.can('animal_event'))
            (
              t('animal.add'),
              () => _push<void>(context, AnimalForm(farm: farm)),
            ),
          (
            '${t('report.title')} · '
                '${t('report.todo', {'count': waiting})}',
            () => _push<void>(context, ReportsPage(farm: farm)),
          ),
          if (building != null)
            (t('herd.filter.title'), () => _choose(context)),
          if (farm.can('building')) ...[
            if (building != null)
              (t('herd.building.edit'), () => _edit(building, species)),
            for (final s in Species.values)
              ('+ ${t(buildingKind(s))}', () => _edit(null, s)),
          ],
          (t('moves.title'), () => _push<void>(context, MovesPage(farm: farm))),
          (
            t('herd.register'),
            () => _push<void>(context, AnimalsPage(farm: farm)),
          ),
        ])
          PopupMenuItem(value: run, child: Text(label)),
      ],
    );
  }

  Future<void> _choose(BuildContext context) async {
    final chosen = await showModalBottomSheet<_Filter>(
      context: context,
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          ListTile(title: Text(t('herd.filter.title'))),
          for (final f in _Filter.values)
            ListTile(
              title: Text(t('herd.filter.${f.name}')),
              selected: _filter == f,
              onTap: () => Navigator.pop(context, f),
            ),
        ],
      ),
    );
    if (chosen != null && mounted) setState(() => _filter = chosen);
  }

  /// What should be looked at: the animal, why, and where a tap leads.
  List<(Animal?, String, String, bool)> _urgent() {
    final limit = farm.today.add(const Duration(days: 14));
    String day(DateTime d) => formatDate(d).substring(0, 5);
    final out = <(Animal?, String, String, bool)>[];
    for (final e in waitingReports(farm).take(2)) {
      out.add((
        null,
        e.tag.isEmpty ? t('animal.${e.species.name}') : shortTag(e.tag),
        t('herd.report_by', {'date': day(e.reportBy!)}),
        true,
      ));
    }
    for (final a in farm.animals) {
      if (a.goneEvent.isNotEmpty) continue;
      final next = breedingPlan(
        a,
        farm.today,
        farm.herdDays(a.kind.species),
      ).where((e) => !e.date.isAfter(limit)).firstOrNull;
      if (next != null) {
        out.add((
          a,
          shortTag(a.tag),
          '${t('herd.next.${next.what}')} ${day(next.date)}',
          true,
        ));
      } else if (a.tagState == TagState.lost) {
        out.add((a, shortTag(a.tag), t('herd.no_tag'), false));
      } else if (_sickNow.contains(a.id)) {
        out.add((a, shortTag(a.tag), t('herd.filter.sick'), false));
      }
    }
    return out;
  }

  /// One button: the animal typed or waiting, otherwise a new one.
  Widget _footer(BuildContext context) {
    final living = farm.animals.where((a) => a.goneEvent.isEmpty).toList();
    final a =
        living.where(_matches).firstOrNull ??
        _urgent().map((u) => u.$1).nonNulls.firstOrNull;
    return FormFooter(
      back: Navigator.canPop(context),
      label: a == null
          ? t('herd.animal.add')
          : a.name.isEmpty
          ? t('herd.open_one', {'name': animalLabel(a)})
          : t('barn.open', {'name': a.name, 'tag': shortTag(a.tag)}),
      onPressed: () => a != null
          ? _open(a)
          : _push<void>(
              context,
              AnimalDataForm(
                farm: farm,
                species:
                    farm.buildings
                        .where((x) => x.id == _current)
                        .firstOrNull
                        ?.species ??
                    farm.buildings.firstOrNull?.species ??
                    Species.cattle,
              ),
            ),
    );
  }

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
    final urgent = _urgent();
    final pressing = {
      for (final u in urgent)
        if (u.$4 && u.$1 != null) u.$1!.id,
    };

    Widget token(Animal a) => _Token(
      animal: a,
      sick: _sick(a),
      pressing: pressing.contains(a.id),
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
            width: pen ? 172 : 82,
            constraints: const BoxConstraints(minHeight: 110),
            // a taken stall is only the animal itself
            padding: EdgeInsets.all(pen || inside.isEmpty ? 3 : 0),
            decoration: BoxDecoration(
              color: over.isNotEmpty ? colors.secondaryContainer : null,
              border: room || pen || inside.isEmpty
                  ? Border.all(
                      color: room ? colors.tertiary : colors.outlineVariant,
                      width: room ? 3 : 1.5,
                    )
                  : null,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                if (pen)
                  Text(label, style: Theme.of(context).textTheme.labelSmall),
                if (inside.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 28),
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

    Widget section(String? title, List<Widget> places) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
          ],
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: places,
          ),
        ],
      ),
    );

    final colors = Theme.of(context).colorScheme;
    return [
      if (buildings.length > 1) ...[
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
      ],
      if (_filter != _Filter.all) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: InputChip(
            label: Text(t('herd.filter.${_filter.name}')),
            onDeleted: () => setState(() => _filter = _Filter.all),
          ),
        ),
        gap,
      ],
      if (_moving != null) ...[Text(t('herd.tip.moving')), gap],
      TourMark(
        'barn.plan',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var r = 0; r < b.rows; r++) ...[
              if (r > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    t('herd.aisle'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ),
              section(null, [
                for (var i = 0; i < b.perRow; i++) place('s$r-$i', '${i + 1}'),
              ]),
            ],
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
          ],
        ),
      ),
      if (unplaced.isNotEmpty)
        section(t('herd.unplaced'), [for (final a in unplaced) token(a)]),
      if (urgent.isNotEmpty) ...[
        Text(
          t('barn.urgent'),
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: colors.tertiary,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (a, name, why, hot) in urgent.take(6))
              SizedBox(
                width: 164,
                child: Material(
                  color: hot ? colors.tertiary : colors.surface,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: colors.tertiary, width: 2),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => a != null
                        ? _open(a)
                        : _push<void>(context, ReportsPage(farm: farm)),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: hot ? colors.onTertiary : null,
                            ),
                          ),
                          Text(
                            why,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: hot ? colors.onTertiary : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        gap,
      ],
      TourMark(
        'barn.search',
        child: TextField(
          controller: _query,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          decoration: InputDecoration(
            hintText: t(
              b.species == Species.cattle ? 'barn.number' : 'herd.search',
            ),
            prefixIcon: const Icon(Icons.search),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(30)),
          ),
          onChanged: (_) => setState(() {
            _shown = null;
            _filter = _Filter.all;
            // go to the building where the first match stands
            final found = living.where(_matches).toList();
            if (found.isNotEmpty && !found.any((a) => a.building == b.id)) {
              final there = found
                  .where((a) => a.building.isNotEmpty)
                  .firstOrNull;
              if (there != null) _current = there.building;
            }
          }),
        ),
      ),
      for (final a in hits.take(4))
        Card(
          child: ListTile(
            leading: FarmIcon(kindIcon(a.kind)),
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
    ];
  }
}

/// One animal on the plan: tap to open, hold to drag.
class _Token extends StatefulWidget {
  const _Token({
    required this.animal,
    required this.sick,
    required this.pressing,
    required this.highlighted,
    required this.dimmed,
    required this.onTap,
  });

  final Animal animal;
  final bool sick, pressing, highlighted, dimmed;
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
    final ink = widget.pressing ? colors.onTertiary : colors.onSurface;
    final box = Container(
      width: 82,
      height: 110,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: widget.pressing
            ? colors.tertiary
            : sick
            ? colors.errorContainer
            : colors.surface,
        border: Border.all(
          color: highlighted || lost
              ? colors.tertiary
              : _hover
              ? colors.primary
              : colors.onSurface,
          width: highlighted
              ? 4
              : _hover || lost
              ? 3
              : 2,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FarmIcon(kindIcon(animal.kind), size: 36, color: ink),
          Text(
            animal.kind.group
                ? t('herd.heads', {'count': animal.count})
                : shortTag(animal.tag),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          Text(
            animal.name.isNotEmpty
                ? animal.name
                : t('herd.kind.${animal.kind.name}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: ink),
          ),
          if (sick || lost)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (sick) Icon(Icons.medical_services, size: 14, color: ink),
                if (lost) Icon(Icons.priority_high, size: 14, color: ink),
              ],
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
    bottomNavigationBar: const FormFooter(),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t('herd.building.edit')),
    ),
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
