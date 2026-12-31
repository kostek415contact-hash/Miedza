import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/sample.dart';
import '../domain/command.dart';
import '../domain/field_work.dart';
import '../l10n/strings.dart';
import 'add_sheet.dart';
import 'deadline_pages.dart';
import 'farm_icons.dart';
import 'field_map.dart';
import 'heard_page.dart';
import 'map_page.dart';
import 'parcel_form.dart';
import 'today_card.dart';
import 'widgets.dart';
import 'work_pages.dart';
import 'kit.dart';

/// "Co dziś robisz?": what waits today and the main works around the button
/// that takes a spoken sentence.
class StartPage extends StatelessWidget {
  const StartPage({super.key, required this.farm});

  final Farm farm;

  /// Icon, label, what it opens and the place of the circle.
  static const _wheel = <(String, String, Object, Offset)>[
    ('spray', 'start.spray', 'spray', Offset(0, 176)),
    ('spread', 'start.fertilisation', 'fertilisation', Offset(24, 60)),
    ('seed', 'start.sowing', WorkKind.sowing, Offset(131, 4)),
    ('plow', 'start.ploughing', WorkKind.ploughing, Offset(238, 60)),
    ('harvest', 'start.harvest', WorkKind.harvest, Offset(262, 176)),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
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
                              const TourButton('start'),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _Rise(
                            child: TourMark(
                              'start.today',
                              child: _Today(farm: farm),
                            ),
                          ),
                          const Spacer(),
                          const SizedBox(height: 12),
                          TourMark(
                            'start.wheel',
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                width: 362,
                                height: 296,
                                child: Stack(
                                  children: [
                                    for (final (icon, label, value, at)
                                        in _wheel)
                                      if (mayEnter(farm, value))
                                        Positioned(
                                          left: at.dx,
                                          top: at.dy,
                                          child: _Circle(
                                            size: 100,
                                            icon: icon,
                                            label: t(label),
                                            onTap: () =>
                                                openEntry(context, farm, value),
                                          ),
                                        ),
                                    if (say)
                                      Positioned(
                                        left: 103,
                                        top: 140,
                                        child: _Pulse(
                                          color: colors.primary,
                                          child: _Circle(
                                            size: 156,
                                            icon: 'mic',
                                            label: t('start.say'),
                                            main: true,
                                            onTap: () => _say(context),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (say)
                            TextButton.icon(
                              onPressed: () => showAddSheet(context, farm),
                              icon: const Icon(Icons.add),
                              label: Text(
                                t('start.other'),
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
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
        for (final (icon, label, value, _) in _wheel)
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
                    const TourButton('start'),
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
    final field =
        choice == 'spray' || choice == 'fertilisation' || choice is WorkKind;
    final growing = farm.crops.any((c) => c.season == farm.season && !c.ended);
    if (!field || !growing) return openEntry(context, farm, choice);
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            HeardPage(farm: farm, choice: choice, sentence: sentence),
      ),
    );
  }
}

/// Up to three urgent things in one card.
class _Today extends StatelessWidget {
  const _Today({required this.farm, this.cards = false});

  final Farm farm;

  /// One card for each thing, as on the computer.
  final bool cards;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final now = farm.today;
    final today = DateTime(now.year, now.month, now.day);
    final tasks = todayTasks(farm);
    void open(Widget page) => Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            ListenableBuilder(listenable: farm, builder: (_, _) => page),
      ),
    );
    Widget row(
      Widget icon,
      String text,
      String? under,
      VoidCallback onTap, {
      bool urgent = false,
    }) {
      final color = urgent ? colors.tertiary : null;
      final content = InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: cards
              ? null
              : BoxDecoration(
                  border: Border(top: BorderSide(color: colors.outlineVariant)),
                ),
          child: Row(
            children: [
              icon,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      text,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                    if (under != null)
                      Text(
                        under,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      );
      if (!cards) return content;
      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        clipBehavior: Clip.antiAlias,
        shape: urgent
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: colors.tertiary, width: 3),
              )
            : null,
        child: content,
      );
    }

    final heading = Text(
      tasks.isEmpty
          ? t('start.nothing')
          : t('start.today', {'count': tasks.length}),
      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
    );
    final rows = [
      if (farm.parcels.isEmpty && farm.can('parcel'))
        row(
          const FarmIcon('map', size: 28),
          t('start.first'),
          null,
          () => open(ParcelForm(farm: farm)),
        ),
      for (final task in tasks.take(3))
        row(
          Icon(
            task.date.isBefore(today)
                ? Icons.warning_amber
                : task.work
                ? Icons.agriculture
                : Icons.notifications_active_outlined,
            color: task.date.isBefore(today) ? colors.tertiary : null,
          ),
          task.text,
          formatDate(task.date),
          () => open(
            task.work
                ? WorkPage(farm: farm, cropId: task.cropId)
                : DeadlinesPage(farm: farm),
          ),
          // due within three days counts as urgent
          urgent: task.date.difference(today).inDays <= 3,
        ),
      row(
        const Icon(Icons.event),
        t('start.more'),
        null,
        () => open(DeadlinesPage(farm: farm)),
      ),
    ];
    if (cards) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [heading, const SizedBox(height: 8), ...rows],
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(padding: const EdgeInsets.all(14), child: heading),
          ...rows,
        ],
      ),
    );
  }
}

class _Circle extends StatelessWidget {
  const _Circle({
    required this.size,
    required this.icon,
    required this.label,
    required this.onTap,
    this.main = false,
  });

  final double size;
  final String icon, label;
  final VoidCallback onTap;
  final bool main;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ink = main ? colors.onPrimary : colors.onSurface;
    return Semantics(
      button: true,
      child: Material(
        color: main ? colors.primary : colors.surfaceContainer,
        shape: CircleBorder(
          side: main
              ? BorderSide.none
              : BorderSide(color: colors.outlineVariant, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: size,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FarmIcon(icon, size: main ? 44 : 34, color: ink),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: main ? 22 : 16,
                        fontWeight: FontWeight.w800,
                        color: ink,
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
}

/// Comes in from below, once.
class _Rise extends StatelessWidget {
  const _Rise({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 1, end: 0),
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOut,
          child: child,
          builder: (_, left, child) => Opacity(
            opacity: 1 - left,
            child: Transform.translate(
              offset: Offset(0, 16 * left),
              child: child,
            ),
          ),
        );
}

/// A ring that breathes a few times and then rests.
class _Pulse extends StatelessWidget {
  const _Pulse({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 3),
          duration: const Duration(milliseconds: 5400),
          child: child,
          builder: (_, v, child) {
            final wave = 1 - (2 * (v % 1) - 1).abs();
            return DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.2),
                    spreadRadius: 9 * wave,
                  ),
                ],
              ),
              child: child,
            );
          },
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

/// A field for a sentence; the keyboard of the phone turns speech into text.
class _SaySheet extends StatefulWidget {
  const _SaySheet(this.farm);

  final Farm farm;

  @override
  State<_SaySheet> createState() => _SaySheetState();
}

class _SaySheetState extends State<_SaySheet> {
  final _field = TextEditingController();
  String get _text => _field.text;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  String _what(Object value) => value is WorkKind
      ? t('work.kind.${value.name}').toLowerCase()
      : t('say.what.$value');

  @override
  Widget build(BuildContext context) {
    final found = spokenEntry(_text);
    final value = found != null && mayEnter(widget.farm, found) ? found : null;
    void go() {
      if (value != null) Navigator.pop(context, (value, _text));
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t('say.title'), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _field,
            autofocus: true,
            textInputAction: TextInputAction.go,
            decoration: InputDecoration(hintText: t('say.hint')),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => go(),
          ),
          const SizedBox(height: 12),
          if (_text.isEmpty) ...[
            Text(t('say.also')),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final example in t('say.examples').split(';'))
                  ActionChip(
                    label: Text(example),
                    onPressed: () => setState(() => _field.text = example),
                  ),
              ],
            ),
          ],
          if (_text.trim().isNotEmpty && value == null) Text(t('say.unknown')),
          if (value != null)
            FilledButton(
              onPressed: go,
              child: Text(t('say.open', {'what': _what(value)})),
            ),
        ],
      ),
    );
  }
}
