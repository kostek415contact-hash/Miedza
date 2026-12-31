import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/maps/parcel_split.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';
import '../common/widgets.dart';
import '../common/stage.dart';

/// Makes two or more parcels out of one.
class SplitParcelPage extends StatefulWidget {
  const SplitParcelPage({super.key, required this.farm, required this.parcel});

  final Farm farm;
  final Parcel parcel;

  @override
  State<SplitParcelPage> createState() => _SplitState();
}

class _SplitState extends State<SplitParcelPage> {
  late final List<(TextEditingController, TextEditingController)> _rows = [
    for (var i = 0; i < 2; i++) _row(i),
  ];

  (TextEditingController, TextEditingController) _row(int i) => (
    TextEditingController(
      text: '${widget.parcel.number}/${String.fromCharCode(65 + i)}',
    ),
    TextEditingController(),
  );

  @override
  void dispose() {
    for (final (a, b) in _rows) {
      a.dispose();
      b.dispose();
    }
    super.dispose();
  }

  List<NewParcel>? _parts() {
    final taken = {
      for (final p in widget.farm.parcels)
        if (p.id != widget.parcel.id) p.number,
    };
    final out = <NewParcel>[];
    for (final (number, area) in _rows) {
      final a = parseHectares(area.text);
      final n = number.text.trim();
      if (a == null || n.isEmpty || !taken.add(n)) return null;
      out.add((number: n, area: a));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final used = _rows.fold(
      0,
      (sum, r) => sum + (parseHectares(r.$2.text) ?? 0),
    );
    final left = widget.parcel.area - used;
    final parts = _parts();
    final season = widget.farm.season;
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('split.title', {'number': widget.parcel.number})),
      ),
      body: PageBody(
        children: [
          Text(t('split.hint', {'season': season})),
          gap,
          for (final (i, (number, area)) in _rows.indexed)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: number,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: t('split.number'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: ValueKey('area$i'),
                        controller: area,
                        keyboardType: decimalKeyboard,
                        inputFormatters: decimalInput,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(labelText: t('split.area')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Text(
            left == 0
                ? t('split.all_used')
                : left > 0
                ? t('split.left', {'area': formatHectares(left)})
                : t('split.too_much', {'area': formatHectares(-left)}),
            textAlign: TextAlign.center,
          ),
          if (left > 0)
            TextButton(
              onPressed: () => setState(() {
                final last = _rows.last.$2;
                last.text = formatHectares(
                  left + (parseHectares(last.text) ?? 0),
                );
              }),
              child: Text(t('split.rest')),
            ),
          TextButton(
            onPressed: () => setState(() {
              final share = widget.parcel.area ~/ _rows.length;
              for (final (i, (_, area)) in _rows.indexed) {
                area.text = formatHectares(
                  i == _rows.length - 1
                      ? widget.parcel.area - share * i
                      : share,
                );
              }
            }),
            child: Text(t('split.equal')),
          ),
          TextButton.icon(
            icon: const Icon(Icons.add),
            label: Text(t('split.more')),
            onPressed: () => setState(() => _rows.add(_row(_rows.length))),
          ),
          gap,
          FilledButton(
            onPressed: parts == null || left != 0 ? null : () => _split(parts),
            child: Text(t('split.do')),
          ),
        ],
      ),
    );
  }

  Future<void> _split(List<NewParcel> parts) async {
    final yes = await confirm(
      context,
      t('split.do'),
      t('split.question', {
        'number': widget.parcel.number,
        'season': widget.farm.season,
      }),
      t('split.do'),
    );
    if (!yes || !mounted) return;
    widget.farm.splitParcel(widget.parcel, parts, widget.farm.season);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }
}

/// Joins the parcel with others into one.
class MergeParcelsPage extends StatefulWidget {
  const MergeParcelsPage({super.key, required this.farm, required this.parcel});

  final Farm farm;
  final Parcel parcel;

  @override
  State<MergeParcelsPage> createState() => _MergeState();
}

class _MergeState extends State<MergeParcelsPage> {
  late final _chosen = <String>{widget.parcel.id};
  late final _number = TextEditingController(text: widget.parcel.number);

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parcels = widget.farm.parcels;
    final picked = [
      for (final p in parcels)
        if (_chosen.contains(p.id)) p,
    ];
    final number = _number.text.trim();
    final free = !parcels.any(
      (p) => !_chosen.contains(p.id) && p.number == number,
    );
    final ready = picked.length > 1 && number.isNotEmpty && free;
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('merge.title')),
      ),
      body: PageBody(
        children: [
          Text(t('merge.hint', {'season': widget.farm.season})),
          gap,
          for (final p in parcels)
            CheckboxListTile(
              title: Text(t('parcel.title', {'number': p.number})),
              subtitle: Text('${formatHectares(p.area)} ha'),
              value: _chosen.contains(p.id),
              onChanged: p.id == widget.parcel.id
                  ? null
                  : (on) => setState(
                      () => on! ? _chosen.add(p.id) : _chosen.remove(p.id),
                    ),
            ),
          gap,
          TextField(
            controller: _number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: t('merge.number')),
          ),
          gap,
          Text(
            t('merge.area', {
              'area': formatHectares(picked.fold(0, (s, p) => s + p.area)),
            }),
            textAlign: TextAlign.center,
          ),
          gap,
          FilledButton(
            onPressed: ready ? () => _merge(picked, number) : null,
            child: Text(t('merge.do')),
          ),
        ],
      ),
    );
  }

  Future<void> _merge(List<Parcel> picked, String number) async {
    final yes = await confirm(
      context,
      t('merge.do'),
      t('merge.question', {
        'numbers': picked.map((p) => p.number).join(', '),
        'season': widget.farm.season,
      }),
      t('merge.do'),
    );
    if (!yes || !mounted) return;
    widget.farm.mergeParcels(picked, number, widget.farm.season);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }
}
