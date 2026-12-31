import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/husbandry.dart';
import '../data/photo_source.dart';
import 'animal_qr.dart';
import 'milk_page.dart';
import '../data/store.dart';
import '../domain/animals.dart';
import '../domain/autofill.dart';
import '../domain/herd_export.dart';
import '../l10n/strings.dart';
import 'animal_tiles.dart';
import 'herd_extras.dart';
import 'herd_moves_page.dart';
import 'farm_icons.dart';
import 'herd_plan.dart';
import 'records_page.dart';
import 'reports_page.dart';
import 'widgets.dart';
import 'stage.dart';

void _open(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

/// One line that names an event.
String animalTitle(AnimalEvent e) =>
    '${t('animal.kind.${e.kind.name}')} · '
    '${e.species == Species.cattle ? e.tag : '${t('animal.${e.species.name}')}, ${t('animal.heads', {'count': e.count})}'}';

class AnimalsPage extends StatelessWidget {
  const AnimalsPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final events = farm.animalEvents;
      final cattle = cattlePresent(events);
      Widget head(String text) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('herd.register')),
          actions: [
            if (hasCamera)
              IconButton(
                icon: const Icon(Icons.qr_code_scanner),
                tooltip: t('qr.scan'),
                onPressed: () => scanAnimal(context, farm),
              ),
            IconButton(
              icon: const Icon(Icons.qr_code_2),
              tooltip: t('qr.print'),
              onPressed: () => printQrSheet(context, farm),
            ),
          ],
        ),
        body: PageBody(
          children: [
            Text(
              [
                t('animal.summary', {
                  'cattle': cattle.length,
                  'pigs': pigsPresent(events),
                }),
                for (final s in [Species.sheep, Species.goats])
                  if (headsPresent(events, s) > 0)
                    '${t('animal.${s.name}')}: ${headsPresent(events, s)}',
              ].join(' · '),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            gap,
            AnimalTiles(farm: farm),
            gap,
            OutlinedButton.icon(
              onPressed: () => _open(context, MilkPage(farm: farm)),
              icon: const Icon(Icons.water_drop_outlined),
              label: Text(t('milk.title')),
            ),
            gap,
            OutlinedButton.icon(
              onPressed: () => _open(context, ReportsPage(farm: farm)),
              icon: const Icon(Icons.assignment_outlined),
              label: Text(
                '${t('report.title')} · '
                '${t('report.todo', {'count': waitingReports(farm).length})}',
              ),
            ),
            gap,
            if (farm.can('animal_event'))
              OutlinedButton(
                onPressed: () => _open(context, AnimalForm(farm: farm)),
                child: Text(t('animal.add')),
              ),
            gap,
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (farm.sees('feeding'))
                  OutlinedButton(
                    onPressed: () => _open(context, FeedingPage(farm: farm)),
                    child: Text(t('feed.title')),
                  ),
                OutlinedButton(
                  onPressed: () => _open(context, OwnersPage(farm: farm)),
                  child: Text(t('owner.title')),
                ),
                OutlinedButton(
                  onPressed: () => _open(context, MovesPage(farm: farm)),
                  child: Text(t('moves.title')),
                ),
                OutlinedButton(
                  onPressed: () => _open(context, HerdDaysPage(farm: farm)),
                  child: Text(t('herd.days.title')),
                ),
                OutlinedButton(
                  onPressed: () => saveToFile(
                    context,
                    'zdarzenia-zwierzat.csv',
                    utf8.encode(
                      animalEventsCsv(events, t('csv.events').split('|'), t),
                    ),
                  ),
                  child: Text(t('herd.export.events')),
                ),
                OutlinedButton(
                  onPressed: () => saveToFile(
                    context,
                    'zwierzeta.csv',
                    utf8.encode(
                      animalsCsv(
                        farm.animals,
                        farm.buildings,
                        t('csv.animals').split('|'),
                        t,
                        owners: {
                          for (final o in farm.presets('herd_owner'))
                            o.id: o.name,
                        },
                      ),
                    ),
                  ),
                  child: Text(t('herd.export.animals')),
                ),
              ],
            ),
            gap,
            Text(t('animal.note')),
            GoneAnimals(farm: farm),
            if (cattle.isNotEmpty) head(t('animal.cattle')),
            for (final MapEntry(key: tag, value: e) in cattle.entries)
              Card(
                child: ListTile(
                  title: Text(tag),
                  subtitle: Text(
                    [
                      if (e.female != null)
                        t(e.female! ? 'animal.female' : 'animal.male'),
                      '${t('animal.kind.${e.kind.name}')} ${formatDate(e.date)}',
                    ].join(' · '),
                  ),
                ),
              ),
            if (events.isNotEmpty) head(t('animal.history')),
            for (final e in inOrder(events).reversed)
              Card(
                child: ListTile(
                  title: Text(animalTitle(e)),
                  subtitle: Text(
                    [
                      formatDate(e.date),
                      if (e.reported != null)
                        t('animal.reported', {'date': formatDate(e.reported!)}),
                      if (e.note.isNotEmpty) e.note,
                    ].join(' · '),
                  ),
                  onTap: () => _open(context, AnimalForm(farm: farm, event: e)),
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// Sold, dead and slaughtered animals, each can be brought back.
class GoneAnimals extends StatelessWidget {
  const GoneAnimals({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) {
    final gone = [
      for (final a in farm.animals)
        if (a.goneEvent.isNotEmpty) a,
    ];
    final events = {for (final e in farm.animalEvents) e.id: e};
    if (gone.isEmpty) return const SizedBox();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gap,
        Text(t('herd.gone'), style: Theme.of(context).textTheme.titleSmall),
        for (final a in gone)
          if (events[a.goneEvent] case final e?)
            Card(
              child: ListTile(
                leading: FarmIcon(kindIcon(a.kind)),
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
                trailing: !farm.mayRemove('animal')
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
    );
  }
}

class AnimalForm extends StatefulWidget {
  const AnimalForm({super.key, required this.farm, this.event});

  final Farm farm;
  final AnimalEvent? event;

  @override
  State<AnimalForm> createState() => _AnimalFormState();
}

class _AnimalFormState extends State<AnimalForm> {
  late final old = widget.event;
  late final _all = widget.farm.animalEvents;
  // the form starts with what was entered last
  late Species _species =
      old?.species ??
      (_all.isEmpty ? Species.cattle : inOrder(_all).last.species);
  late bool _welfare = old?.welfare ?? false;
  late String _owner = old?.owner ?? '';
  late AnimalKind _kind = old?.kind ?? AnimalKind.birth;
  late DateTime _date = old?.date ?? widget.farm.today;
  late bool? _female = old?.female;
  late bool _restricted =
      old?.restricted ??
      inOrder(_all)
          .where((e) => e.species == Species.pigs)
          .lastOrNull
          ?.restricted ??
      false;
  late final _tag = TextEditingController(text: old?.tag ?? 'PL');
  late final _count = TextEditingController(text: '${old?.count ?? ''}');
  late final _mother = TextEditingController(text: old?.mother);
  late final _note = TextEditingController(text: old?.note);
  String? _tagError, _countError;

  @override
  void dispose() {
    _tag.dispose();
    _count.dispose();
    _mother.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cattle = _species == Species.cattle;
    final tag = cattle ? cleanTag(_tag.text) : '';
    final count = cattle ? 1 : int.tryParse(_count.text.trim()) ?? -1;
    final pig = _species == Species.pigs;
    final others = _all.where((e) => e.id != old?.id);
    final here = cattlePresent(others);
    setState(() {
      _tagError = !cattle
          ? null
          : !tagLooksRight(tag)
          ? t('animal.tag_bad')
          : _kind.adds && here.containsKey(tag)
          ? t('animal.tag_taken')
          : null;
      _countError = count < 0 || count == 0 && _kind != AnimalKind.census
          ? t('animal.count_bad')
          : null;
    });
    if (_tagError != null || _countError != null) return;
    final missing = cattle
        ? _kind.removes && !here.containsKey(tag)
        : _kind.removes && count > headsPresent(others, _species);
    if (missing &&
        !await confirm(
          context,
          t('animal.check'),
          t(cattle ? 'animal.not_here' : 'animal.too_many'),
          t('action.save'),
        )) {
      return;
    }
    if (!mounted) return;
    final treated =
        cattle && (_kind == AnimalKind.sale || _kind == AnimalKind.slaughter)
        ? widget.farm.animalByTag(tag)
        : null;
    final until = treated == null
        ? null
        : widget.farm.withdrawalUntil(treated.id, _date);
    if (until != null &&
        !await confirm(
          context,
          t('withdraw.title'),
          t('withdraw.text', {'date': formatDate(until)}),
          t('withdraw.anyway'),
        )) {
      return;
    }
    if (!mounted) return;
    widget.farm.saveAnimalEvent(
      AnimalEvent(
        id: old?.id ?? Store.newId(),
        species: _species,
        kind: _kind,
        date: _date,
        tag: tag,
        count: count,
        female: cattle ? _female : null,
        mother: cattle && _kind == AnimalKind.birth
            ? cleanTag(_mother.text)
            : '',
        note: _note.text.trim(),
        owner: _owner,
        restricted: pig && _restricted,
        welfare: _species.small && _kind == AnimalKind.birth && _welfare,
        reported: old?.reported,
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cattle = _species == Species.cattle;
    final here = cattlePresent(_all);
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('animal.add')),
      ),
      body: PageBody(
        children: [
          SpeciesPicker(
            value: _species,
            onChanged: (s) => setState(() {
              _species = s;
              if (s != Species.pigs && _kind == AnimalKind.census) {
                _kind = AnimalKind.birth;
              }
            }),
          ),
          gap,
          DropdownButtonFormField<AnimalKind>(
            key: ValueKey(_species),
            initialValue: _kind,
            isExpanded: true,
            decoration: InputDecoration(labelText: t('animal.kind')),
            items: [
              for (final k in AnimalKind.values)
                if (_species == Species.pigs || k != AnimalKind.census)
                  DropdownMenuItem(
                    value: k,
                    child: Text(t('animal.kind.${k.name}')),
                  ),
            ],
            onChanged: (v) => setState(() => _kind = v!),
          ),
          gap,
          if (widget.farm.presets('herd_owner').isNotEmpty) ...[
            DropdownButtonFormField<String>(
              initialValue: widget.farm.ownerName(_owner).isEmpty ? '' : _owner,
              decoration: InputDecoration(labelText: t('owner.field')),
              items: [
                DropdownMenuItem(value: '', child: Text(t('owner.mine'))),
                for (final o in widget.farm.presets('herd_owner'))
                  DropdownMenuItem(value: o.id, child: Text(o.name)),
              ],
              onChanged: (v) => setState(() => _owner = v!),
            ),
            gap,
          ],
          DateField(
            label: t('animal.date'),
            value: _date,
            clearable: false,
            onChanged: (d) => setState(() => _date = d!),
          ),
          gap,
          if (cattle) ...[
            SuggestField(
              controller: _tag,
              label: t('animal.tag'),
              capitalization: TextCapitalization.characters,
              options: _kind.removes ? [...here.keys] : const [],
            ),
            if (_tagError != null)
              Text(
                _tagError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (_kind.adds) ...[
              gap,
              SegmentedButton<bool>(
                emptySelectionAllowed: true,
                segments: [
                  ButtonSegment(value: true, label: Text(t('animal.female'))),
                  ButtonSegment(value: false, label: Text(t('animal.male'))),
                ],
                selected: {?_female},
                onSelectionChanged: (v) =>
                    setState(() => _female = v.firstOrNull),
              ),
            ],
            if (_kind == AnimalKind.birth) ...[
              gap,
              SuggestField(
                controller: _mother,
                label: t('animal.mother'),
                capitalization: TextCapitalization.characters,
                options: [
                  for (final e in here.entries)
                    if (e.value.female != false) e.key,
                ],
              ),
            ],
          ] else ...[
            TextField(
              controller: _count,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: t('animal.count'),
                errorText: _countError,
              ),
            ),
            if (_species == Species.pigs)
              SwitchListTile(
                title: Text(t('animal.restricted')),
                subtitle: Text(t('animal.restricted_note')),
                value: _restricted,
                onChanged: (v) => setState(() => _restricted = v),
              ),
            if (_species.small && _kind == AnimalKind.birth) ...[
              SwitchListTile(
                title: Text(t('animal.welfare')),
                subtitle: Text(t('animal.welfare_note')),
                value: _welfare,
                onChanged: (v) => setState(() => _welfare = v),
              ),
              Text(t('animal.small_birth_note')),
            ],
          ],
          gap,
          SuggestField(
            controller: _note,
            label: t('animal.other'),
            options: suggestions(_all.map((e) => e.note)),
          ),
          gap,
          if (widget.farm.can('animal_event'))
            FilledButton(onPressed: _save, child: Text(t('action.save'))),
          if (old != null && widget.farm.mayRemove('animal_event')) ...[
            gap,
            OutlinedButton(
              onPressed: () async {
                final yes = await confirm(
                  context,
                  t('action.delete'),
                  t('animal.confirm_delete'),
                  t('action.delete'),
                );
                if (!yes || !context.mounted) return;
                widget.farm.deleteAnimalEvent(old!.id);
                Navigator.pop(context);
              },
              child: Text(t('action.delete')),
            ),
          ],
        ],
      ),
    );
  }
}
