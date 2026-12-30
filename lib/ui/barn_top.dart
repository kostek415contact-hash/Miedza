import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../domain/models.dart';
import '../domain/herd.dart';
import '../l10n/strings.dart';
import 'animal_card.dart';
import 'farm_icons.dart';
import 'herd_plan.dart';
import 'reports_page.dart';

/// The top of the barn: what needs attention, and finding one animal by the
/// number on its ear.
class BarnTop extends StatefulWidget {
  const BarnTop({super.key, required this.farm});

  final Farm farm;

  @override
  State<BarnTop> createState() => _BarnTopState();
}

class _BarnTopState extends State<BarnTop> {
  final _query = TextEditingController();

  Farm get farm => widget.farm;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _push(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  /// Reports first, then ear tags to replace, then the next two weeks.
  List<(String, VoidCallback?)> _urgent() => [
    for (final e in waitingReports(farm).take(3))
      (
        t('barn.report', {
          'what': t('animal.kind.${e.kind.name}'),
          'left': daysLeft(e.reportBy!, farm.today),
        }),
        () => _push(ReportsPage(farm: farm)),
      ),
    for (final a in farm.animals)
      if (a.goneEvent.isEmpty && a.tagState == TagState.lost)
        (
          t('barn.tag', {'name': animalLabel(a)}),
          () => _push(AnimalCardPage(farm: farm, id: a.id)),
        ),
    for (final d
        in (farm.herdDates..sort((a, b) => a.date.compareTo(b.date)))
            .where(
              (d) => !d.date.isAfter(farm.today.add(const Duration(days: 14))),
            )
            .take(3))
      ('${formatDate(d.date)} · ${t(d.key, d.args)}', null),
  ];

  @override
  Widget build(BuildContext context) {
    final urgent = _urgent();
    final q = foldText(_query.text);
    final found = q.isEmpty
        ? const <Animal>[]
        : [
            for (final a in farm.animals)
              if (a.goneEvent.isEmpty &&
                  (foldText(a.tag).contains(q) || foldText(a.name).contains(q)))
                a,
          ].take(3).toList();
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (urgent.isNotEmpty)
          Card(
            color: colors.tertiaryContainer,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    t('barn.urgent'),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  for (final (text, open) in urgent)
                    InkWell(
                      onTap: open,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Text(text),
                      ),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _query,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          decoration: InputDecoration(
            labelText: t('barn.number'),
            prefixIcon: const Icon(Icons.search),
          ),
          onChanged: (_) => setState(() {}),
        ),
        for (final a in found)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton.icon(
              onPressed: () => _push(AnimalCardPage(farm: farm, id: a.id)),
              icon: FarmIcon(
                speciesIcon(a.kind.species),
                color: colors.onPrimary,
              ),
              label: Text(
                t('barn.open', {
                  'name': animalLabel(a),
                  'tag': shortTag(a.tag),
                }),
              ),
            ),
          ),
      ],
    );
  }
}
