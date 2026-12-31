import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/core/sample.dart';
import '../../domain/assistant/command.dart';
import '../../domain/records/field_work.dart';
import '../../l10n/strings.dart';
import 'add_sheet.dart';
import '../office/deadline_pages.dart';
import '../common/farm_icons.dart';
import '../fields/field_map.dart';
import '../assistant/heard_page.dart';
import '../fields/map_page.dart';
import '../fields/parcel_form.dart';
import 'today_card.dart';
import '../common/widgets.dart';
import '../records/work_pages.dart';
import '../common/kit.dart';
import '../common/mock.dart';

part 'start_today.dart';
part 'start_say.dart';

/// "Co dziś robisz?": what waits today and the main works around the button
/// that takes a spoken sentence.
class StartPage extends StatelessWidget {
  const StartPage({super.key, required this.farm});

  final Farm farm;

  /// Icon, label and what it opens.
  static const _works = <(String, String, Object)>[
    ('seed', 'start.sowing', WorkKind.sowing),
    ('spread', 'start.fertilisation', 'fertilisation'),
    ('spray', 'start.spray', 'spray'),
    ('plow', 'start.ploughing', WorkKind.ploughing),
    ('harvest', 'start.harvest', WorkKind.harvest),
  ];

  @override
  Widget build(BuildContext context) {
    final say = canAddAnything(farm);
    return Scaffold(
      body: SafeArea(
        child: _beside(
          context,
          say,
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                    sliver: SliverFillRemaining(
                      hasScrollBody: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  t('start.title'),
                                  style: const TextStyle(
                                    fontSize: 30,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              TourButton('start', farm: farm),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Appear(
                            child: TourMark(
                              'start.today',
                              child: _Today(farm: farm),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Head(t('start.field_work')),
                          TourMark(
                            'start.wheel',
                            child: Pairs(
                              columns: 3,
                              children: [
                                for (final (icon, label, value) in _works)
                                  if (mayEnter(farm, value))
                                    MenuTile(
                                      icon: icon,
                                      label: t(label),
                                      onTap: () =>
                                          openEntry(context, farm, value),
                                    ),
                                if (say)
                                  MenuTile(
                                    icon: Icons.add,
                                    label: t('start.other'),
                                    onTap: () => showAddSheet(context, farm),
                                  ),
                              ],
                            ),
                          ),
                          if (say) ...[
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(64),
                              ),
                              onPressed: () => _say(context),
                              icon: const Icon(Icons.mic_none, size: 28),
                              label: Text(t('start.say_long')),
                            ),
                          ],
                          const Spacer(),
                          if (farm.mayLoadSample)
                            TextButton.icon(
                              onPressed: farm.loadSample,
                              icon: const Icon(Icons.science_outlined),
                              label: Text(t('sample.try')),
                            ),
                          if (farm.hasSample && farm.isOwner)
                            TextButton.icon(
                              onPressed: farm.removeSample,
                              icon: const Icon(Icons.delete_sweep_outlined),
                              label: Text(t('sample.remove')),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The layout of a wide screen: what waits, big buttons and the fields.
  Widget _beside(
    BuildContext context,
    bool say,
    Widget narrow,
  ) => LayoutBuilder(
    builder: (context, size) {
      if (size.maxWidth < 900) return narrow;
      const title = TextStyle(fontSize: 30, fontWeight: FontWeight.w800);
      final works = [
        for (final (icon, label, value) in _works)
          if (mayEnter(farm, value)) (icon, label, value),
        if (mayEnter(farm, 'paper')) ('receipt', 'start.paper', 'paper'),
      ];
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 440,
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Row(
                  children: [
                    Expanded(child: Text(t('start.title'), style: title)),
                    TourButton('start', farm: farm),
                  ],
                ),
                const SizedBox(height: 8),
                TourMark('start.today', child: _Today(farm: farm, cards: true)),
                TourMark(
                  'start.wheel',
                  child: Column(
                    children: [
                      for (var i = 0; i < works.length; i += 2) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            for (var j = i; j < i + 2; j++) ...[
                              if (j > i) const SizedBox(width: 8),
                              Expanded(
                                child: j >= works.length
                                    ? const SizedBox()
                                    : OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: const Size.fromHeight(
                                            64,
                                          ),
                                        ),
                                        onPressed: () => openEntry(
                                          context,
                                          farm,
                                          works[j].$3,
                                        ),
                                        icon: FarmIcon(works[j].$1, size: 28),
                                        label: Text(t(works[j].$2)),
                                      ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (say) ...[
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(64),
                    ),
                    onPressed: () => _say(context),
                    icon: const FarmIcon('mic', size: 30),
                    label: Text(t('start.say_long')),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 18, 18, 18),
              child: !FieldMap.possible(farm)
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t('fields.title'), style: title),
                        const SizedBox(height: 8),
                        Text(t('start.draw')),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => MapPage(farm: farm),
                            ),
                          ),
                          icon: const FarmIcon('map', size: 26),
                          label: Text(t('map.title')),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(t('fields.title'), style: title),
                        const SizedBox(height: 8),
                        Expanded(
                          child: FieldMap(
                            farm: farm,
                            height: double.infinity,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => MapPage(farm: farm),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      );
    },
  );

  Future<void> _say(BuildContext context) async {
    final said = await showModalBottomSheet<(Object, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _SaySheet(farm),
    );
    if (said == null || !context.mounted) return;
    final (choice, sentence) = said;
    await openSpoken(context, farm, choice, sentence);
  }
}

/// Takes an understood sentence where it can be checked and saved.
Future<void> openSpoken(
  BuildContext context,
  Farm farm,
  Object choice,
  String sentence,
) async {
  final field =
      choice == 'spray' || choice == 'fertilisation' || choice is WorkKind;
  final growing = farm.crops.any((c) => c.season == farm.season && !c.ended);
  if (!field || !growing) return openEntry(context, farm, choice);
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => HeardPage(farm: farm, choice: choice, sentence: sentence),
    ),
  );
}

/// The kinds a sentence can point at, the narrower ones first.
const _kinds = <String, Object>{
  'paper': 'paper',
  'photo': 'photo',
  'note': 'note',
  'animal': 'animal',
  'spray': 'spray',
  'fertilisation': 'fertilisation',
  'harvest': WorkKind.harvest,
  'sowing': WorkKind.sowing,
  'ploughing': WorkKind.ploughing,
  'cultivation': WorkKind.cultivation,
  'harrowing': WorkKind.harrowing,
  'rolling': WorkKind.rolling,
  'mowing': WorkKind.mowing,
};

/// The entry a sentence means, or null.
Object? spokenEntry(String sentence) =>
    _kinds[entryOf(sentence, {
      for (final kind in _kinds.keys) kind: t('say.words.$kind').split(','),
    })];
