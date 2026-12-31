import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/sample.dart';
import '../l10n/strings.dart';
import 'animal_card.dart';
import 'deadline_pages.dart';
import 'demo_shell.dart';
import 'documents_page.dart';
import 'duties_page.dart';
import 'fertilisation_form.dart';
import 'herd_extras.dart';
import 'herd_moves_page.dart';
import 'herd_plan.dart';
import 'integrations_page.dart';
import 'kit.dart';
import 'map_page.dart';
import 'milk_page.dart';
import 'parcel_form.dart';
import 'profit_page.dart';
import 'records_page.dart';
import 'rotation_page.dart';
import 'spray_window_page.dart';
import 'stage.dart';
import 'treatment_form.dart';
import 'warehouse_page.dart';
import 'widgets.dart';
import 'work_pages.dart';

typedef GuideScreen = Widget Function(Farm farm);

/// One thing the user may want to do, and where it is done.
class GuideTopic {
  const GuideTopic(this.id, this.icon, this.page, {this.demo, this.kind});

  final String id;
  final IconData icon;

  /// The screen over the user's own records.
  final GuideScreen page;

  /// The screen over the made-up farm, when it needs a chosen record.
  final GuideScreen? demo;

  /// What the account has to be allowed to see to open its own screen.
  final String? kind;
}

const _crop = '${samplePrefix}c1';

final guideGroups = <(String, List<GuideTopic>)>[
  (
    'fields',
    [
      GuideTopic(
        'parcel',
        Icons.add_location_alt_outlined,
        (f) => ParcelForm(farm: f),
        kind: 'parcel',
      ),
      GuideTopic('map', Icons.map_outlined, (f) => MapPage(farm: f)),
      GuideTopic(
        'work',
        Icons.agriculture_outlined,
        (f) => WorkForm(farm: f),
        demo: (f) => WorkForm(farm: f, cropId: _crop),
        kind: 'work',
      ),
      GuideTopic(
        'spray',
        Icons.water_drop_outlined,
        (f) => TreatmentForm(farm: f),
        demo: (f) => TreatmentForm(farm: f, cropId: _crop),
        kind: 'treatment',
      ),
      GuideTopic(
        'fertiliser',
        Icons.grain,
        (f) => FertilisationForm(farm: f),
        demo: (f) => FertilisationForm(farm: f, cropId: _crop),
        kind: 'fertilisation',
      ),
      GuideTopic('weather', Icons.air, (f) => SprayWindowPage(farm: f)),
      GuideTopic('rotation', Icons.autorenew, (f) => RotationPage(farm: f)),
      GuideTopic(
        'records',
        Icons.fact_check_outlined,
        (f) => RecordsPage(farm: f),
      ),
    ],
  ),
  (
    'barn',
    [
      GuideTopic(
        'plan',
        Icons.grid_view,
        (f) => HerdPlanPage(farm: f),
        kind: 'animal',
      ),
      GuideTopic(
        'moves',
        Icons.route_outlined,
        (f) => HerdPlanPage(farm: f),
        kind: 'animal',
      ),
      GuideTopic(
        'animal',
        Icons.badge_outlined,
        (f) => HerdPlanPage(farm: f),
        demo: (f) => AnimalCardPage(farm: f, id: '${samplePrefix}a0'),
        kind: 'animal',
      ),
      GuideTopic(
        'movelist',
        Icons.list_alt,
        (f) => MovesPage(farm: f),
        kind: 'animal',
      ),
      GuideTopic(
        'milk',
        Icons.local_drink_outlined,
        (f) => MilkPage(farm: f),
        kind: 'animal',
      ),
      GuideTopic(
        'feed',
        Icons.grass,
        (f) => FeedingPage(farm: f),
        kind: 'feeding',
      ),
    ],
  ),
  (
    'stock',
    [
      GuideTopic(
        'warehouse',
        Icons.inventory_2_outlined,
        (f) => WarehousePage(farm: f),
      ),
      GuideTopic(
        'receipt',
        Icons.receipt_long,
        (f) => DocumentsPage(farm: f),
        kind: 'document',
      ),
      GuideTopic(
        'profit',
        Icons.savings_outlined,
        (f) => ProfitPage(farm: f),
        kind: 'document',
      ),
    ],
  ),
  (
    'office',
    [
      GuideTopic('dates', Icons.event_available, (f) => DeadlinesPage(farm: f)),
      GuideTopic(
        'inspection',
        Icons.folder_open,
        (f) => InspectionPage(farm: f),
      ),
      GuideTopic(
        'links',
        Icons.hub_outlined,
        (f) => IntegrationsPage(farm: f),
        kind: 'crop',
      ),
    ],
  ),
];

/// "Gdzie co jest": what you want to do, where it is, and the screen itself
/// to try on a made-up farm.
class GuidePage extends StatefulWidget {
  const GuidePage({super.key, required this.farm});

  final Farm farm;

  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> {
  var _query = '';
  String _open = '';

  bool _found(GuideTopic topic) {
    final q = foldText(_query);
    return q.isEmpty ||
        foldText(
          '${t('guide.${topic.id}.title')} ${t('guide.${topic.id}.path')} '
          '${t('guide.${topic.id}.steps')}',
        ).contains(q);
  }

  void _show(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  Widget _topic(GuideTopic topic) {
    final farm = widget.farm;
    final open = _open == topic.id || _query.isNotEmpty;
    final allowed = switch (topic.kind) {
      null => true,
      'document' || 'feeding' => farm.sees(topic.kind!),
      final k => farm.can(k),
    };
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: Icon(topic.icon, size: 30),
            title: Text(
              t('guide.${topic.id}.title'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(t('guide.${topic.id}.path')),
            trailing: Icon(open ? Icons.expand_less : Icons.expand_more),
            onTap: () =>
                setState(() => _open = _open == topic.id ? '' : topic.id),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, step) in t(
                    'guide.${topic.id}.steps',
                  ).split('|').indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('${i + 1}. $step'),
                    ),
                  const SizedBox(height: 6),
                  FilledButton.icon(
                    icon: const Icon(Icons.visibility_outlined),
                    label: Text(t('guide.demo')),
                    onPressed: () =>
                        _show(DemoShell(page: topic.demo ?? topic.page)),
                  ),
                  if (allowed)
                    TextButton(
                      onPressed: () => _show(
                        ListenableBuilder(
                          listenable: farm,
                          builder: (_, _) => topic.page(farm),
                        ),
                      ),
                      child: Text(t('guide.own')),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final groups = [
      for (final (id, topics) in guideGroups)
        (id, topics.where(_found).toList()),
    ].where((g) => g.$2.isNotEmpty).toList();
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('guide.title')),
      ),
      body: PageBody(
        children: [
          Text(t('guide.about')),
          gap,
          TextField(
            decoration: InputDecoration(
              labelText: t('guide.search'),
              prefixIcon: const Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          gap,
          if (groups.isEmpty) Text(t('guide.none')),
          for (final (id, topics) in groups)
            Group(
              title: t('guide.group.$id'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final topic in topics) _topic(topic)],
              ),
            ),
        ],
      ),
    );
  }
}
