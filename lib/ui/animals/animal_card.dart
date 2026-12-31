import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/core/farm.dart';
import '../../data/core/husbandry.dart';
import '../../data/core/store.dart';
import '../../data/sync/updater.dart';
import '../../data/registers/vet_register.dart';
import '../../domain/animals/animals.dart';
import '../../domain/records/autofill.dart';
import '../../domain/office/business.dart';
import '../../domain/records/field_work.dart';
import '../../domain/animals/herd.dart';
import '../../domain/animals/vet.dart';
import '../../l10n/strings.dart';
import '../common/farm_icons.dart';
import 'herd_moves_page.dart';
import 'herd_plan.dart';
import '../common/stage.dart';
import '../common/widgets.dart';
import '../common/kit.dart';
import '../home/add_sheet.dart';
import 'milk_page.dart';
import '../common/mock.dart';

part 'animal_data_form.dart';
part 'treating_form.dart';
part 'leave_form.dart';

void _open(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

String ageLabel(DateTime born, DateTime today) {
  var months = (today.year - born.year) * 12 + today.month - born.month;
  if (today.day < born.day) months--;
  if (months < 0) months = 0;
  return t('herd.age', {'years': months ~/ 12, 'months': months % 12});
}

Future<DateTime?> _pickDay(BuildContext context, DateTime today) =>
    showDatePicker(
      context: context,
      initialDate: today,
      firstDate: DateTime(today.year - 2),
      lastDate: today,
    );

/// Everything about one animal. Pops "show" or "move" for the plan.
class AnimalCardPage extends StatelessWidget {
  const AnimalCardPage({super.key, required this.farm, required this.id});

  final Farm farm;
  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final a = farm.animals.where((x) => x.id == id).firstOrNull;
      if (a == null || a.goneEvent.isNotEmpty) {
        return Scaffold(
          bottomNavigationBar: const FormFooter(),
          appBar: AppBar(automaticallyImplyLeading: false),
          body: const SizedBox(),
        );
      }
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(animalLabel(a)),
          actions: [
            TourButton('animal', farm: farm),
            IconButton(
              tooltip: t('herd.animal.edit'),
              icon: const Icon(Icons.edit),
              onPressed: () => _open(
                context,
                AnimalDataForm(farm: farm, species: a.kind.species, animal: a),
              ),
            ),
          ],
        ),
        bottomNavigationBar: FormFooter(
          label: a.place.isEmpty ? null : t('herd.show'),
          onPressed: () => Navigator.pop(context, 'show'),
        ),
        body: PageBody(children: _content(context, a)),
      );
    },
  );

  List<Widget> _content(BuildContext context, Animal a) {
    final pig = a.kind.species == Species.pigs;
    final building = farm.buildings
        .where((b) => b.id == a.building)
        .firstOrNull;
    final log = farm.treatings.where((x) => x.animal == a.id).toList();
    Widget row(String key, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(t(key)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    Widget box(List<Widget> children, {Color? color}) => Card(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
    Widget head(String key) =>
        Text(t(key), style: Theme.of(context).textTheme.titleMedium);
    final plan = breedingPlan(a, farm.today, farm.herdDays(a.kind.species));
    final next = plan.firstOrNull;
    Future<void> mark(String field) async {
      final day = await _pickDay(context, farm.today);
      if (day == null) return;
      final iso = day.toIso8601String().substring(0, 10);
      farm.saveAnimal(
        a.change({
          'heat': null,
          'bred': null,
          'calved': null,
          field: iso,
          if (field == 'calved') 'kind': HerdKind.mother(a.kind.species).name,
        }),
      );
    }

    Future<void> leave(AnimalKind kind) async {
      final done = await Navigator.push<bool>(
        context,
        MaterialPageRoute<bool>(
          builder: (_) => LeaveForm(farm: farm, animal: a, kind: kind),
        ),
      );
      if (done == true && context.mounted) Navigator.pop(context);
    }

    final breeds = a.kind.breeds && a.female != false && farm.can('animal');
    final movable =
        farm.can('animal') &&
        farm.buildings.any((b) => b.species == a.kind.species);
    final sells = farm.can('animal') && farm.can('animal_event');
    final history = <(DateTime, Widget)>[
      for (final x in log)
        (
          x.date,
          Card(
            child: ListTile(
              title: Text(
                x.what,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                [
                  [
                    formatDate(x.date),
                    x.drug,
                    if (x.days > 1) t('herd.days', {'days': x.days}),
                    x.vet,
                  ].where((s) => s.isNotEmpty).join(' · '),
                  if (x.milkUntil case final d? when !d.isBefore(farm.today))
                    t('herd.milk_until', {'date': formatDate(d)}),
                  if (x.meatUntil case final d? when !d.isBefore(farm.today))
                    t('herd.meat_until', {'date': formatDate(d)}),
                ].where((s) => s.isNotEmpty).join('\n'),
              ),
              trailing: !(farm.mayRemove('vet_treatment'))
                  ? null
                  : IconButton(
                      tooltip: t('action.delete'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final yes = await confirm(
                          context,
                          t('action.delete'),
                          t('herd.health.delete'),
                          t('action.delete'),
                        );
                        if (yes) farm.deleteTreating(x.id);
                      },
                    ),
            ),
          ),
        ),
      for (final (day, key) in [
        (a.heat, 'herd.field.heat'),
        (a.bred, 'herd.field.bred'),
        (a.calved, 'herd.field.gave_birth.${a.kind.species.name}'),
      ])
        if (day != null) (day, InfoCard(title: t(key), sub: formatDate(day))),
    ]..sort((x, y) => y.$1.compareTo(x.$1));
    return [
      TourMark(
        'animal.head',
        child: InfoCard(
          leading: FarmIcon(kindIcon(a.kind), size: 48),
          title: a.tag,
          sub: [
            t('herd.kind.${a.kind.name}'),
            if (a.born case final born?) ageLabel(born, farm.today),
            ?building?.name,
            if (a.place.isNotEmpty) placeLabel(a.place),
            if (!a.kind.group && a.tagState != TagState.present)
              t('herd.tag.${a.tagState.name}'),
          ].join(' · '),
        ),
      ),
      if (next != null)
        InfoCard(
          title: '${t('herd.next.${next.what}')}: ${formatDate(next.date)}',
          sub: t('herd.estimate'),
          warn: true,
        ),
      Head(t('animal.save')),
      TourMark(
        'animal.actions',
        child: Pairs(
          children: [
            if (farm.can('vet_treatment'))
              MenuTile(
                icon: Icons.favorite_border,
                label: t('animal.act.treat'),
                onTap: () =>
                    _open(context, TreatingForm(farm: farm, animal: a)),
              ),
            if (breeds)
              MenuTile(
                icon: Icons.favorite_border,
                label: t('animal.act.heat'),
                onTap: () => mark('heat'),
              ),
            if (breeds)
              MenuTile(
                icon: Icons.favorite_border,
                label: t('animal.act.bred'),
                onTap: () => mark('bred'),
              ),
            if (a.kind.species == Species.cattle && a.female != false)
              MenuTile(
                icon: Icons.local_drink_outlined,
                label: t('animal.act.milk'),
                onTap: () => _open(context, MilkPage(farm: farm)),
              ),
            if (movable)
              MenuTile(
                icon: Icons.swap_horiz,
                label: t('animal.act.move'),
                onTap: () => Navigator.pop(context, 'move'),
              ),
            if (sells)
              MenuTile(
                icon: Icons.payments_outlined,
                label: t('animal.act.sell'),
                onTap: () => leave(AnimalKind.sale),
              ),
          ],
        ),
      ),
      Head(t('animal.history_head')),
      if (history.isEmpty) Text(t('herd.health.none')),
      for (final (_, card) in history) card,
      TourMark(
        'animal.place',
        child: Fold(
          title: t('animal.details'),
          children: [
            box([
              row('herd.field.kind', t('herd.kind.${a.kind.name}')),
              if (a.kind.group) row('animal.count', '${a.count}'),
              if (a.female case final female?)
                row(
                  'herd.field.sex',
                  t(female ? 'animal.female' : 'animal.male'),
                ),
              if (a.born case final born?) ...[
                row('herd.field.born', formatDate(born)),
                row('herd.field.age', ageLabel(born, farm.today)),
              ],
              row(pig ? 'herd.field.own_number' : 'animal.tag', a.tag),
              if (farm.ownerName(a.owner) case final owner
                  when owner.isNotEmpty)
                row('owner.field', owner),
            ]),
            box([
              row(
                'herd.field.building',
                building?.name ?? t('herd.place.none'),
              ),
              if (building != null && a.place.isNotEmpty) ...[
                row('herd.field.keeping', t('herd.keeping.${a.place[0]}')),
                row('herd.field.place', placeLabel(a.place)),
              ],
              if (farm.buildings.where((b) => b.id == a.toBuilding).firstOrNull
                  case final to?)
                row('moves.planned', '${to.name}, ${placeLabel(a.toPlace)}'),
              gap,
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (farm.can('animal') &&
                      farm.buildings.any((b) => b.species == a.kind.species))
                    OutlinedButton(
                      onPressed: () =>
                          _open(context, MovesPage(farm: farm, animal: a.id)),
                      child: Text(t('moves.plan')),
                    ),
                ],
              ),
            ]),
            if (a.kind.breeds && a.female != false)
              box([
                head('herd.breeding'),
                if (a.heat case final d?) row('herd.field.heat', formatDate(d)),
                if (a.bred case final d?) row('herd.field.bred', formatDate(d)),
                if (a.calved case final d?)
                  row(
                    'herd.field.gave_birth.${a.kind.species.name}',
                    formatDate(d),
                  ),
                for (final e in plan)
                  row('herd.next.${e.what}', formatDate(e.date)),
                Text(t('herd.estimate')),
                gap,
                if (farm.can('animal'))
                  OutlinedButton(
                    onPressed: () => mark('calved'),
                    child: Text(t('herd.gave_birth.${a.kind.species.name}')),
                  ),
              ]),
            if (!a.kind.group)
              box([
                head('herd.tag_state'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in TagState.values)
                      ChoiceChip(
                        label: Text(t('herd.tag.${s.name}')),
                        selected: a.tagState == s,
                        onSelected: !farm.can('animal')
                            ? null
                            : (_) => farm.saveAnimal(
                                a.change({'tag_state': s.name}),
                              ),
                      ),
                  ],
                ),
              ]),
            if (sells)
              OutlinedButton(
                onPressed: () => leave(AnimalKind.death),
                child: Text(t('animal.kind.death')),
              ),
          ],
        ),
      ),
    ];
  }
}
