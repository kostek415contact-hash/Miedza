import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/core/husbandry.dart';
import '../../data/core/farm.dart';
import '../../data/imports/ocr.dart';
import '../../data/device/open_file.dart';
import '../../data/device/photo_source.dart';
import '../../data/core/store.dart';
import '../../domain/records/autofill.dart';
import '../../domain/office/business.dart';
import '../../domain/records/field_work.dart';
import '../../domain/records/live_reading.dart';
import '../../domain/records/reading.dart';
import '../../l10n/strings.dart';
import 'documents_page.dart';
import '../records/live_scan_page.dart';
import '../common/stage.dart';
import '../common/widgets.dart';
import '../common/mock.dart';
import '../common/file_drop.dart';

class DocumentForm extends StatefulWidget {
  const DocumentForm({
    super.key,
    required this.farm,
    this.paper,
    this.sale = false,
  });

  final Farm farm;
  final Paper? paper;

  /// A new document starts as a sale.
  final bool sale;

  @override
  State<DocumentForm> createState() => _DocumentFormState();
}

class _DocumentFormState extends State<DocumentForm> {
  late final _id = widget.paper?.id ?? Store.newId();
  late var _kind = widget.paper?.kind ?? PaperKind.invoice;
  late var _sale = widget.paper?.sale ?? widget.sale;
  late var _date = widget.paper?.date ?? widget.farm.today;
  late var _payBy = widget.paper?.payBy;
  late final _number = TextEditingController(text: widget.paper?.number);
  late final _party = TextEditingController(text: widget.paper?.party);
  late final _lines = [...?widget.paper?.lines];

  /// A file just chosen, written when the document is saved.
  (String, List<int>)? _picked;

  var _reading = false;

  /// Said under the form after something was read into it.
  String _read = '';

  /// The sum printed on the paper, to compare the lines with.
  double? _printed;

  /// A name the farm already uses for what was read, so that the warehouse
  /// does not get the same thing twice.
  String _ownName(String read) {
    var best = 0.8;
    var name = read;
    for (final p in widget.farm.papers) {
      for (final l in p.lines) {
        final same = likeness(read, l.name);
        // other digits mean another strength or size
        if (same > best && _digits(read) == _digits(l.name)) {
          best = same;
          name = l.name;
        }
      }
    }
    return name;
  }

  String _digits(String s) =>
      RegExp(r'\d+').allMatches(s).map((m) => m[0]).join('-');

  /// The machine and the crop of an earlier line, while they still exist.
  Line _asBefore(Line line, Line? before) {
    if (before == null) return line;
    final crop = widget.farm.crops
        .where((c) => c.id == before.cropId)
        .firstOrNull;
    final used = !_sale && line.category.usedByRecords;
    return Line(
      name: line.name,
      category: line.category,
      quantity: line.quantity,
      unit: line.unit,
      value: line.value,
      cropId: !used && crop != null && crop.season == widget.farm.season
          ? crop.id
          : '',
      machineId:
          !_sale &&
              line.category == Category.machine &&
              widget.farm.machines.any((m) => m.id == before.machineId)
          ? before.machineId
          : '',
    );
  }

  /// Puts what was read into the empty fields; lines only into an empty list.
  void _fill(Reading r) {
    setState(() {
      if (r.empty) {
        _read = t('paper.read_nothing');
        return;
      }
      _date = r.date ?? _date;
      _printed = r.total ?? _printed;
      if (_number.text.isEmpty) _number.text = r.number;
      if (_party.text.isEmpty) _party.text = r.party;
      if (_lines.isEmpty) {
        for (final l in r.lines) {
          final name = _ownName(l.name);
          // as last time, or as everything from this seller
          final before = lastLine(widget.farm, name, _party.text, sale: _sale);
          final like =
              before ?? usualLine(widget.farm, _party.text, sale: _sale);
          _lines.add(
            _asBefore(
              Line(
                name: name,
                category: like?.category ?? guessCategory(widget.farm, name),
                quantity: l.quantity,
                unit: l.unit,
                value: l.value,
              ),
              like,
            ),
          );
        }
        // at least the money, when the rows could not be told apart
        if (_lines.isEmpty && r.total != null) {
          _lines.add(
            Line(
              name: t('paper.whole'),
              category:
                  usualLine(widget.farm, _party.text, sale: _sale)?.category ??
                  Category.other,
              value: r.total!,
            ),
          );
        }
      }
      _read = [
        t('paper.verify'),
        if (r.currency.isNotEmpty)
          t(r.converted ? 'paper.converted' : 'paper.foreign', {
            'currency': r.currency,
          }),
        if (r.kind.startsWith('KOR')) t('paper.kind.kor'),
        if (r.kind == 'ZAL') t('paper.kind.zal'),
        if (r.kind == 'ROZ') t('paper.kind.roz'),
      ].join('\n');
    });
  }

  Future<void> _live() async {
    final result = await Navigator.push<LiveResult>(
      context,
      MaterialPageRoute(builder: (_) => const LiveScanPage()),
    );
    if (result == null || !mounted) return;
    if (result.photo case final shot?) {
      final bytes = await File(shot).readAsBytes();
      if (!mounted) return;
      setState(() => _picked = ('jpg', bytes));
    }
    _fill(result.reading);
  }

  Future<void> _paste() async {
    final text = TextEditingController();
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('paper.paste')),
        content: TextField(controller: text, maxLines: 10, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t('action.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t('paper.read_pasted')),
          ),
        ],
      ),
    );
    if (yes == true && mounted) _fill(parseText(text.text.split('\n')));
  }

  /// Another paper with the same number, or the same money on the same day.
  bool _twice() {
    final number = _number.text.trim().toLowerCase();
    final sum = _lines.fold(0.0, (s, l) => s + l.value);
    return widget.farm.papers.any(
      (p) =>
          p.id != _id &&
          p.kind == _kind &&
          p.sale == _sale &&
          (number.isNotEmpty &&
                  p.number.toLowerCase() == number &&
                  p.party.toLowerCase() == _party.text.trim().toLowerCase() ||
              sum > 0 &&
                  (p.total - sum).abs() < 0.005 &&
                  DateUtils.isSameDay(p.date, _date)),
    );
  }

  void _zoom(ImageProvider image) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('paper.photo')),
        ),
        body: InteractiveViewer(
          maxScale: 8,
          child: Center(child: Image(image: image)),
        ),
      ),
    ),
  );

  /// Reads the attached picture or PDF.
  Future<void> _readFile() async {
    final extension = _extension;
    setState(() => _reading = true);
    Directory? temp;
    try {
      var file = widget.farm.attachment(_id, extension);
      if (_picked case (_, final bytes)) {
        temp = await Directory.systemTemp.createTemp('miedza-read');
        file = File('${temp.path}/page.$extension')..writeAsBytesSync(bytes);
      }
      final rows = await readRows(file!);
      if (mounted) _fill(parseText(rows));
    } catch (e) {
      if (mounted) {
        setState(() => _read = '${t('paper.read_error')}\n$e');
      }
    } finally {
      await temp?.delete(recursive: true);
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<void> _ksef() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['xml'],
    );
    if (file == null) return;
    final reading = parseKsef(
      utf8.decode(await file.readAsBytes(), allowMalformed: true),
    );
    if (!mounted) return;
    if (reading == null) {
      setState(() => _read = t('paper.not_ksef'));
    } else {
      _fill(reading);
    }
  }

  @override
  void initState() {
    super.initState();
    if (canDrop) listenForDrop(_dropped);
  }

  @override
  void dispose() {
    if (canDrop) stopDrop();
    _number.dispose();
    _party.dispose();
    super.dispose();
  }

  String get _extension => _picked?.$1 ?? widget.paper?.file ?? '';

  Future<void> _camera() async {
    final shot = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 3000,
      maxHeight: 3000,
      imageQuality: 88,
    );
    if (shot == null) return;
    final bytes = await shot.readAsBytes();
    if (!mounted) return;
    setState(() => _picked = ('jpg', bytes));
    if (_lines.isEmpty && canRead('jpg')) await _readFile();
  }

  Future<void> _file() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: _kinds,
    );
    if (file == null) return;
    await _attach(file.name, await file.readAsBytes());
  }

  static const _kinds = ['pdf', 'jpg', 'jpeg', 'png', 'webp'];

  /// The first dropped file of a kind the form takes.
  Future<void> _dropped(List<String> paths) async {
    for (final path in paths) {
      if (!_kinds.contains(path.split('.').last.toLowerCase())) continue;
      try {
        await _attach(path, await File(path).readAsBytes());
      } on FileSystemException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t('file.error', {'error': e.message}))),
          );
        }
      }
      return;
    }
  }

  Future<void> _attach(String name, Uint8List bytes) async {
    final extension = name.split('.').last.toLowerCase();
    if (!mounted) return;
    setState(() => _picked = (extension, bytes));
    if (_lines.isEmpty && canRead(extension)) await _readFile();
  }

  Future<void> _line([int? index]) async {
    final result = await showDialog<(Line?,)>(
      context: context,
      builder: (context) => _LineDialog(
        farm: widget.farm,
        line: index == null ? null : _lines[index],
        sale: _sale,
        count: _kind == PaperKind.count,
        party: _party.text,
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

  Future<void> _save() async {
    if (_lines.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('paper.needs_line'))));
      return;
    }
    if (_kind != PaperKind.count && _twice()) {
      final yes = await confirm(
        context,
        t('paper.twice_title'),
        t('paper.twice'),
        t('action.save'),
      );
      if (!yes || !mounted) return;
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
        payBy: _sale || _kind == PaperKind.count ? null : _payBy,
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
        automaticallyImplyLeading: false,
        title: Text(t(widget.paper == null ? 'paper.add' : 'paper.edit')),
      ),
      body: PageBody(
        maxWidth: 1100,
        children: split(
          context,
          [
            SegmentedButton<PaperKind>(
              segments: [
                for (final k in PaperKind.values)
                  ButtonSegment(
                    value: k,
                    label: Text(t('paper.kind.${k.name}')),
                  ),
              ],
              selected: {_kind},
              onSelectionChanged: (v) => setState(() => _kind = v.first),
            ),
            gap,
            if (canDrop) ...[
              Container(
                height: isWide(context) ? 220 : 90,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outline,
                    width: 2,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.file_download_outlined, size: 40),
                    Text(t('paper.drop')),
                  ],
                ),
              ),
              gap,
            ],
            if (!count && Platform.isAndroid) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                ),
                onPressed: _reading ? null : _live,
                icon: const Icon(Icons.document_scanner),
                label: Text(t('paper.live')),
              ),
              gap,
            ],
            if (hasCamera) ...[
              OutlinedButton.icon(
                onPressed: _camera,
                icon: const Icon(Icons.photo_camera),
                label: Text(t('paper.take_photo')),
              ),
              gap,
            ],
            Pairs(
              columns: 1,
              children: [
                OutlinedButton.icon(
                  onPressed: _file,
                  icon: const Icon(Icons.attach_file),
                  label: Text(t('paper.pick_file')),
                ),
                if (!count)
                  OutlinedButton.icon(
                    onPressed: _ksef,
                    icon: const Icon(Icons.description_outlined),
                    label: Text(t('paper.ksef')),
                  ),
              ],
            ),
            if (!count && canRead(_extension)) ...[
              gap,
              OutlinedButton.icon(
                onPressed: _reading ? null : _readFile,
                icon: const Icon(Icons.document_scanner_outlined),
                label: Text(t(_reading ? 'paper.reading' : 'paper.read')),
              ),
            ],
            if (!count) LinkRow(label: t('paper.paste'), onTap: _paste),
            gap,
          ],
          [
            if (!count) ...[
              Head(t('paper.verify')),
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
              SuggestField(
                controller: _party,
                label: t(_sale ? 'paper.buyer' : 'paper.seller'),
                capitalization: TextCapitalization.words,
                options: suggestions([
                  for (final p in widget.farm.papers)
                    if (p.sale == _sale) p.party,
                ]),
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
                      if (l.quantity != 0)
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
              if (_printed case final printed?
                  when (_lines.fold(0.0, (s, l) => s + l.value) - printed)
                          .abs() >
                      0.05)
                Text(
                  t('paper.sum_differs', {'total': formatMoney(printed)}),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
            gap,
            if (image &&
                (_picked != null || saved != null && saved.existsSync())) ...[
              () {
                final ImageProvider provider = _picked != null
                    ? MemoryImage(Uint8List.fromList(_picked!.$2))
                    : FileImage(saved!);
                return InkWell(
                  onTap: () => _zoom(provider),
                  child: Image(
                    image: provider,
                    height: 260,
                    fit: BoxFit.contain,
                  ),
                );
              }(),
              Text(t('paper.tap_to_zoom'), textAlign: TextAlign.center),
            ],
            if (_extension == 'pdf') Text(t('paper.pdf_attached')),
            if (_picked == null && saved != null && saved.existsSync()) ...[
              gap,
              OutlinedButton.icon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final error = await openFile(saved.path);
                  if (error != null) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(t('file.error', {'error': error})),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.open_in_new),
                label: Text(t('paper.open_file')),
              ),
            ],
            gap,
            if (_read.isNotEmpty) ...[
              gap,
              Text(
                _read,
                style: TextStyle(color: Theme.of(context).colorScheme.tertiary),
              ),
            ],
            if (!count && !_sale) ...[
              gap,
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text(t('paper.paid')),
                    selected: _payBy == null,
                    onSelected: (_) => setState(() => _payBy = null),
                  ),
                  ChoiceChip(
                    label: Text(t('paper.unpaid')),
                    selected: _payBy != null,
                    onSelected: (_) => setState(
                      () => _payBy ??= _date.add(const Duration(days: 14)),
                    ),
                  ),
                ],
              ),
              if (_payBy != null) ...[
                gap,
                DateField(
                  label: t('paper.pay_by'),
                  value: _payBy,
                  clearable: false,
                  onChanged: (d) => setState(() => _payBy = d ?? _payBy),
                ),
              ],
            ],
            if (widget.paper != null) ...[
              gap,
              if (widget.farm.mayRemove('document'))
                TextButton(onPressed: _delete, child: Text(t('action.delete'))),
            ],
          ],
        ),
      ),
      bottomNavigationBar: FormFooter(
        label: widget.farm.can('document') ? t('action.save') : null,
        onPressed: _save,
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
    this.party = '',
  });

  final Farm farm;
  final Line? line;
  final bool sale, count;
  final String party;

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
    // shown, not typed in: prices change from one delivery to the next
    String? lastPriceText() {
      final paid = widget.sale || !widget.farm.seesMoney
          ? null
          : widget.farm.lastPrice(_name, _unit);
      return paid == null
          ? null
          : t('price.last', {
              'price': paid.price.toStringAsFixed(2).replaceAll('.', ','),
              'unit': t('unit.$_unit'),
              'date': formatDate(paid.date),
            });
    }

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
            onSelected: (v) => setState(() {
              _name = v;
              final before = lastLine(
                widget.farm,
                v,
                widget.party,
                sale: widget.sale,
              );
              if (widget.line != null || before == null) return;
              _category = before.category;
              _unit = before.unit;
              _machine = before.machineId;
            }),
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
                  key: ValueKey(_unit),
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
                helperText: lastPriceText(),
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
