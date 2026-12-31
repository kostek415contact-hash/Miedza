import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../l10n/strings.dart';
import '../home/add_sheet.dart';
import '../animals/animal_pages.dart';
import '../fields/crop_form.dart';
import '../common/farm_icons.dart';
import 'fertilisation_form.dart';
import 'field_log.dart';
import 'other_use_form.dart';
import '../fields/photo_pages.dart';
import 'records_page.dart';
import 'treatment_form.dart';
import '../common/widgets.dart';
import '../common/stage.dart';
import '../common/mock.dart';
import '../guide/tour.dart';

enum _Kind { spray, fertiliser, work, other }

typedef _Entry = ({
  DateTime date,
  _Kind kind,
  String icon,
  String title,
  String subtitle,
  bool done,
  VoidCallback open,
});

/// Everything done and planned on the farm, one day after another.
class JournalPage extends StatefulWidget {
  const JournalPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends State<JournalPage> {
  /// Null shows everything.
  _Kind? _filter;
  int _shown = 60;

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  List<_Entry> _entries() {
    final farm = widget.farm;
    final numbers = {for (final p in farm.allParcels) p.id: p.number};
    String parcel(String number) =>
        number.isEmpty ? '' : t('parcel.title', {'number': number});
    String join(Iterable<String> parts) =>
        parts.where((s) => s.isNotEmpty).join(' · ');
    return [
      for (final e in fieldLog(farm))
        (
          date: e.step.date,
          kind: switch (e.step.page) {
            TreatmentForm() => _Kind.spray,
            FertilisationForm() => _Kind.fertiliser,
            _ => _Kind.work,
          },
          icon: switch (e.step.page) {
            TreatmentForm() => 'spray',
            FertilisationForm() => 'spread',
            _ => 'tractor',
          },
          title: '${e.step.title} · ${e.crop.name}',
          subtitle: join([parcel(e.parcels), ...e.step.notes]),
          done: e.step.done,
          open: () => _open(e.step.page ?? CropForm(farm: farm, crop: e.crop)),
        ),
      for (final x in farm.otherUses)
        (
          date: x.date,
          kind: _Kind.spray,
          icon: 'spray',
          title: '${t('use.kind.${x.kind.name}')} · ${x.name}',
          subtitle: join([x.crop, x.place]),
          done: true,
          open: () => _open(OtherUseForm(farm: farm, use: x)),
        ),
      for (final x in farm.animalEvents)
        (
          date: x.date,
          kind: _Kind.other,
          icon: 'cow',
          title: animalTitle(x),
          subtitle: join([
            if (x.reported != null)
              t('animal.reported', {'date': formatDate(x.reported!)}),
            x.note,
          ]),
          done: true,
          open: () => _open(AnimalForm(farm: farm, event: x)),
        ),
      for (final x in farm.photos)
        (
          date: x.date,
          kind: _Kind.other,
          icon: 'cam',
          title: t('journal.photo'),
          subtitle: join([parcel(numbers[x.parcelId] ?? ''), x.note]),
          done: true,
          open: () => _open(PhotoForm(farm: farm, photo: x)),
        ),
    ];
  }

  Widget _table(List<_Entry> entries) => Card(
    clipBehavior: Clip.antiAlias,
    child: DataTable(
      showCheckboxColumn: false,
      dataRowMaxHeight: double.infinity,
      columns: [
        DataColumn(label: Text(t('journal.date'))),
        DataColumn(label: Text(t('journal.what'))),
        DataColumn(label: Text(t('journal.details'))),
      ],
      rows: [
        for (final e in entries)
          DataRow(
            onSelectChanged: (_) => e.open(),
            cells: [
              DataCell(
                Text(
                  e.done
                      ? _day(e.date)
                      : '${_day(e.date)} · ${t('journal.planned')}',
                ),
              ),
              DataCell(Text(e.title)),
              DataCell(Text(e.subtitle)),
            ],
          ),
      ],
    ),
  );

  String _day(DateTime d) => d.year == widget.farm.today.year
      ? '${d.day} ${t('month.${d.month}')}'
      : '${d.day} ${t('month.${d.month}')} ${d.year}';

  static Widget _marked(bool first, Widget row) =>
      first ? TourMark('journal.list', child: row) : row;

  @override
  Widget build(BuildContext context) {
    final farm = widget.farm;
    final all = [
      for (final e in _entries())
        if (_filter == null || e.kind == _filter) e,
    ];
    final planned = [
      for (final e in all)
        if (!e.done) e,
    ]..sort((a, b) => a.date.compareTo(b.date));
    final done = [
      for (final e in all)
        if (e.done) e,
    ]..sort((a, b) => b.date.compareTo(a.date));
    final head = Theme.of(context).textTheme.titleSmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w800,
    );
    Widget title(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
      child: Text(text, style: head),
    );
    DateTime? last;
    return Scaffold(
      bottomNavigationBar: FormFooter(
        mark: 'journal.export',
        label: t('journal.export'),
        icon: Icons.download,
        onPressed: () => _open(ExportPage(farm: farm)),
        back: Navigator.canPop(context),
      ),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('journal.title')),
      ),
      body: PageBody(
        maxWidth: 1100,
        children: [
          TourMark(
            'journal.filter',
            child: Wrap(
              spacing: 6,
              children: [
                for (final (kind, key) in const [
                  (null, 'journal.all'),
                  (_Kind.spray, 'journal.sprays'),
                  (_Kind.fertiliser, 'journal.fertilisers'),
                  (_Kind.work, 'journal.works'),
                ])
                  ChoiceChip(
                    label: Text(t(key)),
                    selected: _filter == kind,
                    onSelected: (_) => setState(() => _filter = kind),
                  ),
              ],
            ),
          ),
          gap,
          if (all.isEmpty) ...[
            Text(t('journal.empty'), textAlign: TextAlign.center),
            gap,
            FilledButton(
              onPressed: () => showAddSheet(context, farm),
              child: Text(t('add.action')),
            ),
          ],
          if (isWide(context) && all.isNotEmpty)
            TourMark(
              'journal.list',
              child: _table([...planned, ...done.take(_shown)]),
            ),
          if (!isWide(context) && planned.isNotEmpty)
            title(t('journal.planned')),
          for (final e in isWide(context) ? <_Entry>[] : planned)
            _EntryRow(entry: e, date: _day(e.date)),
          for (final e in isWide(context) ? <_Entry>[] : done.take(_shown)) ...[
            if (e.date != last) title(_day(last = e.date)),
            _marked(e == done.first, _EntryRow(entry: e)),
          ],
          if (done.length > _shown)
            OutlinedButton(
              onPressed: () => setState(() => _shown += 60),
              child: Text(t('journal.more')),
            ),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, this.date});

  final _Entry entry;

  /// Shown for planned entries, which are not grouped by day.
  final String? date;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final subtitle = [?date, entry.subtitle].where((s) => s.isNotEmpty);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: CircleAvatar(
            radius: 20,
            backgroundColor: entry.done ? colors.primary : colors.tertiary,
            child: FarmIcon(
              entry.icon,
              color: entry.done ? colors.onPrimary : colors.onTertiary,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              title: Text(entry.title),
              subtitle: subtitle.isEmpty ? null : Text(subtitle.join(' · ')),
              trailing: Icon(entry.done ? Icons.check : Icons.schedule),
              onTap: entry.open,
            ),
          ),
        ),
      ],
    );
  }
}
