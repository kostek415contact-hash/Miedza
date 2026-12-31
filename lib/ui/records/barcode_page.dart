import 'dart:io';

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/core/husbandry.dart';
import '../../data/core/farm.dart';
import '../../data/imports/ocr.dart';
import '../../data/registers/register_asset.dart';
import '../../data/core/store.dart';
import '../../domain/system/accounts.dart';
import '../../domain/records/barcode.dart';
import '../../domain/office/business.dart';
import '../../domain/fields/crop_catalog.dart';
import '../../domain/records/field_work.dart';
import '../../domain/records/preset.dart';
import '../../domain/records/treatment.dart';
import '../../l10n/strings.dart';
import '../money/documents_page.dart';
import 'fertilisation_form.dart';
import 'treatment_form.dart';
import '../common/widgets.dart';
import '../common/stage.dart';

const _form = 'barcode';

const _categories = [
  Category.spray,
  Category.fertiliser,
  Category.seed,
  Category.feed,
  Category.medicine,
  Category.other,
];

/// What a package is, told by its bar code or its label, and into the
/// warehouse with it.
class BarcodePage extends StatefulWidget {
  const BarcodePage({super.key, required this.farm});

  final Farm farm;

  @override
  State<BarcodePage> createState() => _BarcodeState();
}

class _BarcodeState extends State<BarcodePage> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _size = TextEditingController();
  final _count = TextEditingController(text: '1');
  final _price = TextEditingController();
  Category _category = Category.spray;
  String _unit = 'l';
  String? _note;
  var _busy = false;

  /// Names read off a label, to choose from.
  List<String> _found = const [];

  Farm get farm => widget.farm;

  @override
  void dispose() {
    for (final c in [_code, _name, _size, _count, _price]) {
      c.dispose();
    }
    super.dispose();
  }

  Preset? _known(String code) =>
      farm.presets(_form).where((p) => p.data['code'] == code).firstOrNull;

  /// What the farm remembers about the code.
  void _take(String read) {
    final code = productCode(read);
    if (code.isEmpty) return;
    final known = _known(code);
    setState(() {
      _code.text = code;
      _found = const [];
      if (known == null) {
        _name.clear();
        _size.clear();
        _note = 'pack.new';
      } else {
        final d = known.data;
        _name.text = known.name;
        _category =
            Category.values.asNameMap()[d['category']] ?? Category.other;
        _unit = d['unit'] as String? ?? 'kg';
        _size.text = '${d['size'] ?? ''}'.replaceAll('.', ',');
        _note = 'pack.known';
      }
    });
  }

  Future<void> _photo(Future<void> Function(String path) read) async {
    final photo = await ImagePicker().pickImage(source: ImageSource.camera);
    if (photo == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await read(photo.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t('pack.failed', {'error': e}))));
      }
    } finally {
      final file = File(photo.path);
      if (file.existsSync()) file.deleteSync();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() => _photo((path) async {
    final scanner = BarcodeScanner();
    try {
      final codes = await scanner.processImage(InputImage.fromFilePath(path));
      final read = [for (final c in codes) ?c.rawValue];
      if (!mounted) return;
      if (read.isEmpty) return setState(() => _note = 'pack.none');
      // the number of a product before any other code on the package
      _take(
        read.firstWhere(
          (c) => validCode(productCode(c)),
          orElse: () => read.first,
        ),
      );
    } finally {
      await scanner.close();
    }
  });

  Future<void> _label() => _photo((path) async {
    final text = (await readRows(File(path))).join('\n');
    final seeds = [for (final key in cropCatalog.keys) t(key)];
    final spray = namesIn(text, [for (final p in register.products) p.name]);
    final fertiliser = namesIn(text, farm.fertiliserRegister);
    final other = namesIn(text, [
      for (final c in _categories) ...farm.stockNames(c),
      ...seeds,
    ]);
    final size = packageSize(text);
    if (!mounted) return;
    setState(() {
      _found = {...spray, ...fertiliser, ...other}.toList();
      if (_found.isNotEmpty) _choose(_found.first);
      if (size != null) {
        _size.text = '${size.$1}'
            .replaceAll(RegExp(r'\.0$'), '')
            .replaceAll('.', ',');
        _unit = size.$2;
      }
      _note = _found.isEmpty ? 'pack.label_none' : 'pack.label_read';
    });
  });

  /// A name from a list also tells what kind of thing it is.
  void _choose(String name) {
    _name.text = name;
    if (register.byName(name) != null) {
      _category = Category.spray;
    } else if (farm.fertiliserRegister.contains(name)) {
      _category = Category.fertiliser;
    } else if (cropCatalog.keys.any((k) => t(k) == name)) {
      _category = Category.seed;
    } else {
      for (final c in _categories) {
        if (farm.stockNames(c).contains(name)) _category = c;
      }
    }
  }

  void _say(String key) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t(key))));

  /// Keeps what the code stands for. False when something is missing.
  bool _remember() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      _say('pack.needed');
      return false;
    }
    final code = _code.text.trim();
    if (code.isNotEmpty && farm.can('preset')) {
      farm.savePreset(
        Preset(
          id: _known(code)?.id ?? Store.newId(),
          form: _form,
          name: name,
          data: {
            'code': code,
            'category': _category.name,
            'unit': _unit,
            'size': positive(_size.text),
          },
        ),
      );
    }
    return true;
  }

  void _add() {
    if (!_remember()) return;
    final size = positive(_size.text), count = positive(_count.text);
    if (size == null || count == null) return _say('pack.needed_size');
    farm.savePaper(
      Paper(
        id: Store.newId(),
        kind: PaperKind.receipt,
        date: farm.today,
        lines: [
          Line(
            name: _name.text.trim(),
            category: _category,
            quantity: size * count,
            unit: _unit,
            value: positive(_price.text) ?? 0,
          ),
        ],
      ),
    );
    _price.clear();
    _count.text = '1';
    _say('pack.added');
  }

  void _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final name = _name.text.trim();
      final paid = farm.seesMoney ? farm.lastPrice(name, _unit) : null;
      final stock = [
        for (final s in warehouse(farm.papers, farm.used))
          if (s.name.toLowerCase() == name.toLowerCase())
            '${formatQuantity(s.quantity)} ${t('unit.${s.key.unit}')}',
      ];
      Widget number(TextEditingController c, String label) => TextField(
        controller: c,
        keyboardType: decimalKeyboard,
        inputFormatters: decimalInput,
        decoration: InputDecoration(labelText: t(label)),
      );
      return Scaffold(
        bottomNavigationBar: FormFooter(
          label: farm.can('document') ? t('pack.add') : null,
          onPressed: _add,
        ),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('pack.title')),
        ),
        body: PageBody(
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (Platform.isAndroid) ...[
              Material(
                color: const Color(0xFF2A2B26),
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _busy ? null : _scan,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 40,
                      horizontal: 16,
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.qr_code_scanner,
                          color: Colors.white,
                          size: 48,
                        ),
                        gap,
                        Text(
                          t('pack.code'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              gap,
              OutlinedButton.icon(
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(t('pack.label')),
                onPressed: _busy ? null : _label,
              ),
              gap,
            ],
            TextField(
              controller: _code,
              decoration: InputDecoration(labelText: t('pack.typed')),
              textInputAction: TextInputAction.search,
              onSubmitted: _take,
            ),
            if (_note case final note?) ...[gap, Text(t(note))],
            if (_found.length > 1)
              Wrap(
                spacing: 6,
                children: [
                  for (final n in _found)
                    ActionChip(
                      label: Text(n),
                      onPressed: () => setState(() => _choose(n)),
                    ),
                ],
              ),
            gap,
            SuggestField(
              controller: _name,
              label: t('pack.name'),
              options: farm.stockNames(_category),
              search: _category == Category.spray ? register.search : null,
              onChanged: (_) => setState(() {}),
            ),
            gap,
            DropdownButtonFormField<Category>(
              key: ValueKey(_category),
              initialValue: _category,
              isExpanded: true,
              decoration: InputDecoration(labelText: t('paper.category_label')),
              items: [
                for (final c in _categories)
                  DropdownMenuItem(
                    value: c,
                    child: Text(t('paper.category.${c.name}')),
                  ),
              ],
              onChanged: (v) => setState(() => _category = v!),
            ),
            gap,
            Row(
              spacing: 8,
              children: [
                Expanded(child: number(_size, 'pack.size')),
                DropdownButton<String>(
                  value: _unit,
                  items: [
                    for (final u in stockUnits)
                      DropdownMenuItem(value: u, child: Text(t('unit.$u'))),
                  ],
                  onChanged: (v) => setState(() => _unit = v!),
                ),
                Expanded(child: number(_count, 'pack.count')),
              ],
            ),
            gap,
            if (farm.seesMoney) number(_price, 'pack.price'),
            if (paid != null)
              Text(
                t('price.last', {
                  'price': paid.price.toStringAsFixed(2).replaceAll('.', ','),
                  'unit': t('unit.$_unit'),
                  'date': formatDate(paid.date),
                }),
              ),
            if (stock.isNotEmpty)
              Text(t('pack.stock', {'amount': stock.join(', ')})),
            gap,
            if (farm.can('preset'))
              TextButton(
                onPressed: () {
                  if (_remember()) _say('pack.remembered');
                },
                child: Text(t('pack.remember')),
              ),
            if (_category == Category.spray &&
                name.isNotEmpty &&
                farm.can('treatment'))
              OutlinedButton(
                onPressed: () {
                  _remember();
                  _open(
                    TreatmentForm(
                      farm: farm,
                      product: UsedProduct(
                        name: name,
                        dose: '',
                        permitNo: register.byName(name)?.permitNo ?? '',
                      ),
                    ),
                  );
                },
                child: Text(t('pack.treatment')),
              ),
            if (_category == Category.fertiliser &&
                name.isNotEmpty &&
                farm.can('fertilisation'))
              OutlinedButton(
                onPressed: () {
                  _remember();
                  _open(FertilisationForm(farm: farm, name: name));
                },
                child: Text(t('pack.fertilisation')),
              ),
          ],
        ),
      );
    },
  );
}
