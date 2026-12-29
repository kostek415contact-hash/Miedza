import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';

import '../data/farm.dart';
import '../data/photo_source.dart';
import '../data/store.dart';
import '../domain/business.dart';
import '../domain/field_work.dart';
import '../l10n/strings.dart';
import 'widgets.dart';

/// Złoty with a comma and two places.
String formatMoney(double v) =>
    '${v.toStringAsFixed(2).replaceAll('.', ',')} zł';

/// A quantity without trailing zeros.
String formatQuantity(double v) {
  var s = v.toStringAsFixed(3);
  s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return s.replaceAll('.', ',');
}

/// Zero for an empty field, null for text which is not a number.
double? amount(String text) {
  if (text.trim().isEmpty) return 0;
  final v = double.tryParse(text.trim().replaceAll(',', '.'));
  return v != null && v >= 0 && v.isFinite ? v : null;
}

String paperTitle(Paper p) => [
  t('paper.kind.${p.kind.name}'),
  if (p.number.isNotEmpty) p.number,
  if (p.party.isNotEmpty) p.party,
].join(' · ');

/// Names the farm already uses, to be picked rather than typed again.
List<String> knownNames(Farm farm, Category category) => {
  for (final p in farm.papers)
    for (final l in p.lines)
      if (l.category == category) l.name,
  if (category == Category.spray)
    for (final x in farm.treatments)
      for (final p in x.products) p.name,
  if (category == Category.fertiliser)
    for (final f in farm.fertilisations) f.name,
  if (category == Category.seed)
    for (final c in farm.crops) c.name,
}.toList()..sort();

class DocumentsPage extends StatefulWidget {
  const DocumentsPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  var _search = '';

  Farm get farm => widget.farm;

  /// Looked for in the seller, the number, the date and the lines.
  bool _matches(Paper p) => [
    paperTitle(p),
    formatDate(p.date),
    for (final l in p.lines) l.name,
  ].join(' ').toLowerCase().contains(_search.trim().toLowerCase());

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final all = farm.papers;
      final papers = all.where(_matches).toList();
      return Scaffold(
        appBar: AppBar(title: Text(t('paper.title'))),
        body: PageBody(
          children: [
            FilledButton.icon(
              onPressed: () => openPaper(context, farm),
              icon: const Icon(Icons.add),
              label: Text(t('paper.add')),
            ),
            gap,
            if (all.isEmpty)
              Text(t('paper.empty'), textAlign: TextAlign.center)
            else ...[
              TextField(
                onChanged: (v) => setState(() => _search = v),
                decoration: InputDecoration(
                  labelText: t('paper.search'),
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
              gap,
            ],
            for (final p in papers)
              Card(
                child: ListTile(
                  leading: Icon(
                    p.kind == PaperKind.count
                        ? Icons.inventory_2_outlined
                        : p.sale
                        ? Icons.south_west
                        : Icons.receipt_long,
                  ),
                  title: Text(paperTitle(p)),
                  subtitle: Text(
                    [
                      formatDate(p.date),
                      p.lines.map((l) => l.name).join(', '),
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: p.kind == PaperKind.count
                      ? null
                      : Text(
                          '${p.sale ? '+' : '−'}${formatMoney(p.total)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                  onTap: () => openPaper(context, farm, p),
                ),
              ),
          ],
        ),
      );
    },
  );
}

void openPaper(BuildContext context, Farm farm, [Paper? paper]) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DocumentForm(farm: farm, paper: paper),
      ),
    );

class DocumentForm extends StatefulWidget {
  const DocumentForm({super.key, required this.farm, this.paper});

  final Farm farm;
  final Paper? paper;

  @override
  State<DocumentForm> createState() => _DocumentFormState();
}

class _DocumentFormState extends State<DocumentForm> {
  late final _id = widget.paper?.id ?? Store.newId();
  late var _kind = widget.paper?.kind ?? PaperKind.invoice;
  late var _sale = widget.paper?.sale ?? false;
  late var _date = widget.paper?.date ?? widget.farm.today;
  late final _number = TextEditingController(text: widget.paper?.number);
  late final _party = TextEditingController(text: widget.paper?.party);
  late final _lines = [...?widget.paper?.lines];

  /// A file just chosen, written when the document is saved.
  (String, List<int>)? _picked;

  @override
  void dispose() {
    _number.dispose();
    _party.dispose();
    super.dispose();
  }

  String get _extension => _picked?.$1 ?? widget.paper?.file ?? '';

  Future<void> _camera() async {
    final shot = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 2000,
      maxHeight: 2000,
      imageQuality: 85,
    );
    if (shot == null) return;
    final bytes = await shot.readAsBytes();
    if (mounted) setState(() => _picked = ('jpg', bytes));
  }

  Future<void> _file() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final extension = file.name.split('.').last.toLowerCase();
    if (mounted) setState(() => _picked = (extension, bytes));
  }

  Future<void> _line([int? index]) async {
    final result = await showDialog<(Line?,)>(
      context: context,
      builder: (context) => _LineDialog(
        farm: widget.farm,
        line: index == null ? null : _lines[index],
        sale: _sale,
        count: _kind == PaperKind.count,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      final line = result.$1;
      if (line == null) {
        _lines.removeAt(index!);
      } else if (index == null) {
        _lines.add(line);
      } else {
        _lines[index] = line;
      }
    });
  }

  void _save() {
    if (_lines.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('paper.needs_line'))));
      return;
    }
    if (_picked case (final extension, final bytes)) {
      final file = widget.farm.attachment(_id, extension);
      if (file != null) {
        file.parent.createSync(recursive: true);
        file.writeAsBytesSync(bytes, flush: true);
      }
    }
    widget.farm.savePaper(
      Paper(
        id: _id,
        kind: _kind,
        date: _date,
        sale: _sale && _kind != PaperKind.count,
        number: _number.text.trim(),
        party: _party.text.trim(),
        file: _extension,
        lines: _lines,
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final yes = await confirm(
      context,
      t('action.delete'),
      t('paper.confirm_delete'),
      t('action.delete'),
    );
    if (!yes || !mounted) return;
    widget.farm.deletePaper(widget.paper!);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final count = _kind == PaperKind.count;
    final File? saved = widget.farm.attachment(_id, _extension);
    final image = _extension.isNotEmpty && _extension != 'pdf';
    return Scaffold(
      appBar: AppBar(
        title: Text(t(widget.paper == null ? 'paper.add' : 'paper.edit')),
      ),
      body: PageBody(
        children: [
          SegmentedButton<PaperKind>(
            segments: [
              for (final k in PaperKind.values)
                ButtonSegment(value: k, label: Text(t('paper.kind.${k.name}'))),
            ],
            selected: {_kind},
            onSelectionChanged: (v) => setState(() => _kind = v.first),
          ),
          gap,
          if (!count) ...[
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(t('paper.cost'))),
                ButtonSegment(value: true, label: Text(t('paper.sale'))),
              ],
              selected: {_sale},
              onSelectionChanged: (v) => setState(() => _sale = v.first),
            ),
            gap,
          ],
          DateField(
            label: t('paper.date'),
            value: _date,
            clearable: false,
            onChanged: (d) => setState(() => _date = d ?? _date),
          ),
          if (!count) ...[
            gap,
            TextField(
              controller: _number,
              decoration: InputDecoration(labelText: t('paper.number')),
            ),
            gap,
            TextField(
              controller: _party,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: t(_sale ? 'paper.buyer' : 'paper.seller'),
              ),
            ),
          ],
          gap,
          for (final (i, l) in _lines.indexed)
            Card(
              child: ListTile(
                title: Text(l.name),
                subtitle: Text(
                  [
                    t('paper.category.${l.category.name}'),
                    if (l.quantity > 0)
                      '${formatQuantity(l.quantity)} ${t('unit.${l.unit}')}',
                  ].join(' · '),
                ),
                trailing: count ? null : Text(formatMoney(l.value)),
                onTap: () => _line(i),
              ),
            ),
          OutlinedButton.icon(
            onPressed: _line,
            icon: const Icon(Icons.add),
            label: Text(t('paper.add_line')),
          ),
          if (!count && _lines.isNotEmpty) ...[
            gap,
            Text(
              t('paper.total', {
                'total': formatMoney(_lines.fold(0, (s, l) => s + l.value)),
              }),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
          gap,
          if (_picked != null && image)
            Image.memory(
              Uint8List.fromList(_picked!.$2),
              height: 260,
              fit: BoxFit.contain,
            )
          else if (image && saved != null && saved.existsSync())
            Image.file(saved, height: 260, fit: BoxFit.contain),
          if (_extension == 'pdf') Text(t('paper.pdf_attached')),
          if (_picked == null && saved != null && saved.existsSync()) ...[
            gap,
            OutlinedButton.icon(
              onPressed: () => OpenFilex.open(saved.path),
              icon: const Icon(Icons.open_in_new),
              label: Text(t('paper.open_file')),
            ),
          ],
          gap,
          if (hasCamera) ...[
            OutlinedButton.icon(
              onPressed: _camera,
              icon: const Icon(Icons.photo_camera),
              label: Text(t('paper.take_photo')),
            ),
            gap,
          ],
          OutlinedButton.icon(
            onPressed: _file,
            icon: const Icon(Icons.attach_file),
            label: Text(t('paper.pick_file')),
          ),
          gap,
          FilledButton(onPressed: _save, child: Text(t('action.save'))),
          if (widget.paper != null) ...[
            gap,
            TextButton(onPressed: _delete, child: Text(t('action.delete'))),
          ],
        ],
      ),
    );
  }
}

/// Returns (line,) to keep it, (null,) to remove it, nothing when given up.
class _LineDialog extends StatefulWidget {
  const _LineDialog({
    required this.farm,
    required this.line,
    required this.sale,
    required this.count,
  });

  final Farm farm;
  final Line? line;
  final bool sale, count;

  @override
  State<_LineDialog> createState() => _LineDialogState();
}

class _LineDialogState extends State<_LineDialog> {
  late var _category =
      widget.line?.category ?? (widget.sale ? Category.other : Category.spray);
  late var _name = widget.line?.name ?? '';
  late var _unit = widget.line?.unit ?? 'kg';
  late var _crop = widget.line?.cropId ?? '';
  late var _machine = widget.line?.machineId ?? '';
  late final _quantity = TextEditingController(
    text: widget.line == null || widget.line!.quantity == 0
        ? ''
        : formatQuantity(widget.line!.quantity),
  );
  late final _value = TextEditingController(
    text: widget.line == null || widget.line!.value == 0
        ? ''
        : widget.line!.value.toStringAsFixed(2).replaceAll('.', ','),
  );
  String? _nameError, _quantityError, _valueError;

  @override
  void dispose() {
    _quantity.dispose();
    _value.dispose();
    super.dispose();
  }

  void _ok() {
    final q = amount(_quantity.text), v = amount(_value.text);
    final needsQuantity =
        widget.count || (!widget.sale && _category.usedByRecords);
    setState(() {
      _nameError = _name.trim().isEmpty ? t('error.required') : null;
      _quantityError =
          q == null ||
              (needsQuantity &&
                  !widget.count &&
                  positive(_quantity.text) == null)
          ? t('paper.bad_number')
          : null;
      _valueError = v == null ? t('paper.bad_number') : null;
    });
    if (_nameError != null || _quantityError != null || _valueError != null) {
      return;
    }
    Navigator.pop(context, (
      Line(
        name: _name.trim(),
        category: _category,
        quantity: q!,
        unit: _unit,
        value: widget.count ? 0 : v!,
        // bought materials reach a crop through their use
        cropId: !widget.sale && _category.usedByRecords ? '' : _crop,
        machineId: !widget.sale && _category == Category.machine
            ? _machine
            : '',
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final crops = widget.farm.crops;
    final machines = widget.farm.machines;
    final categories = [
      for (final c in Category.values)
        if (!widget.count || c.stocked) c,
    ];
    if (!categories.contains(_category)) _category = categories.first;
    return AlertDialog(
      scrollable: true,
      title: Text(t('paper.line')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<Category>(
            initialValue: _category,
            isExpanded: true,
            decoration: InputDecoration(labelText: t('paper.category_label')),
            items: [
              for (final c in categories)
                DropdownMenuItem(
                  value: c,
                  child: Text(t('paper.category.${c.name}')),
                ),
            ],
            onChanged: (v) => setState(() => _category = v!),
          ),
          gap,
          Autocomplete<String>(
            key: ValueKey(_category),
            initialValue: TextEditingValue(text: _name),
            optionsBuilder: (value) {
              final typed = value.text.trim().toLowerCase();
              return knownNames(
                widget.farm,
                _category,
              ).where((n) => n.toLowerCase().contains(typed)).take(8);
            },
            onSelected: (v) => _name = v,
            fieldViewBuilder: (context, controller, focus, submit) => TextField(
              controller: controller,
              focusNode: focus,
              onChanged: (v) => _name = v,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: t('paper.name'),
                errorText: _nameError,
                helperText: _category == Category.seed
                    ? t('paper.seed_hint')
                    : null,
                helperMaxLines: 3,
              ),
            ),
          ),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _quantity,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: t('paper.quantity'),
                    errorText: _quantityError,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 90,
                child: DropdownButtonFormField<String>(
                  initialValue: _unit,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: t('paper.unit')),
                  items: [
                    for (final u in stockUnits)
                      DropdownMenuItem(value: u, child: Text(t('unit.$u'))),
                  ],
                  onChanged: (v) => _unit = v!,
                ),
              ),
            ],
          ),
          if (!widget.count) ...[
            gap,
            TextField(
              controller: _value,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: t('paper.value'),
                errorText: _valueError,
              ),
            ),
            if (widget.sale || !_category.usedByRecords) ...[
              gap,
              DropdownButtonFormField<String>(
                initialValue: crops.any((c) => c.id == _crop) ? _crop : '',
                isExpanded: true,
                decoration: InputDecoration(labelText: t('paper.crop')),
                items: [
                  DropdownMenuItem(value: '', child: Text(t('paper.no_crop'))),
                  for (final c in crops)
                    DropdownMenuItem(
                      value: c.id,
                      child: Text(
                        [
                          c.plotLabel,
                          c.name,
                          '${c.season}',
                        ].where((s) => s.isNotEmpty).join(' '),
                      ),
                    ),
                ],
                onChanged: (v) => _crop = v!,
              ),
            ],
            if (!widget.sale &&
                _category == Category.machine &&
                machines.isNotEmpty) ...[
              gap,
              DropdownButtonFormField<String>(
                initialValue: machines.any((m) => m.id == _machine)
                    ? _machine
                    : '',
                isExpanded: true,
                decoration: InputDecoration(labelText: t('paper.machine')),
                items: [
                  DropdownMenuItem(value: '', child: Text('—')),
                  for (final m in machines)
                    DropdownMenuItem(value: m.id, child: Text(m.name)),
                ],
                onChanged: (v) => _machine = v!,
              ),
            ],
          ],
        ],
      ),
      actions: [
        if (widget.line != null)
          TextButton(
            onPressed: () => Navigator.pop(context, (null,)),
            child: Text(t('action.delete')),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('action.cancel')),
        ),
        TextButton(onPressed: _ok, child: Text(t('action.ok'))),
      ],
    );
  }
}
