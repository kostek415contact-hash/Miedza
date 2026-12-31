import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/imports/field_list_save.dart';
import '../../data/imports/xlsx.dart';
import '../../domain/office/field_list.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';
import 'field_list_place.dart';
import '../common/stage.dart';
import '../common/widgets.dart';

/// Picks the sheet with the list of operations and shows what it holds before
/// anything is saved.
Future<void> importFieldList(BuildContext context, Farm farm) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  try {
    final picked = await FilePicker.pickFile();
    if (picked == null) return;
    final wrong = <int>[];
    final rows = readFieldList(readXlsxRows(await picked.readAsBytes()), wrong);
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => FieldListPage(farm: farm, rows: rows, wrong: wrong),
      ),
    );
  } on FormatException {
    messenger.showSnackBar(SnackBar(content: Text(t('list.not_list'))));
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(t('file.error', {'error': e}))),
    );
  }
}

class FieldListPage extends StatelessWidget {
  const FieldListPage({
    super.key,
    required this.farm,
    required this.rows,
    this.wrong = const [],
  });

  final Farm farm;
  final List<ListRow> rows;
  final List<int> wrong;

  void _save(BuildContext context) {
    final added = saveFieldList(farm, rows);
    // the newest season of the list is the one to look at
    if (!rows.any((r) => r.season == farm.season)) {
      farm.setSeason(rows.map((r) => r.season).reduce((a, b) => a > b ? a : b));
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t('list.done', {'count': added}))));
    final numbers = {for (final r in rows) r.number};
    // at once: fetch the borders and mark where every crop grows
    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(
        builder: (_) => FieldListPlacePage(
          farm: farm,
          parcelIds: {
            for (final p in farm.parcels)
              if (numbers.contains(p.number)) p.id,
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<ListRow>>{};
    for (final r in rows) {
      (groups['${r.season}|${r.number}|${r.label}|${r.crop}'] ??= []).add(r);
    }
    final keys = groups.keys.toList()..sort();
    final fresh = newParcels(farm, rows);
    final allowed = [
      'parcel',
      'crop',
      'work',
      'treatment',
      'fertilisation',
    ].every(farm.can);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('list.title')),
      ),
      body: PageBody(
        children: [
          Text(t('list.intro', {'count': rows.length})),
          if (fresh.isNotEmpty)
            Text(t('list.new_parcels', {'numbers': fresh.join(', ')})),
          if (wrong.isNotEmpty)
            Text(
              t('list.wrong', {'rows': wrong.join(', ')}),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          gap,
          for (final k in keys)
            if (groups[k] case final g?)
              Card(
                child: ListTile(
                  title: Text(
                    '${g.first.number} ${g.first.label} · ${g.first.crop}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    t('list.group', {
                      'season': g.first.season,
                      'area': formatHectares(g.first.ares),
                      'count': g.length,
                    }),
                  ),
                ),
              ),
        ],
      ),
      bottomNavigationBar: FormFooter(
        label: allowed && rows.isNotEmpty ? t('import.save') : null,
        onPressed: () => _save(context),
      ),
    );
  }
}
