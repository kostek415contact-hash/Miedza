import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/store.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import 'widgets.dart';

class ParcelForm extends StatefulWidget {
  const ParcelForm({super.key, required this.farm, this.parcel});

  final Farm farm;
  final Parcel? parcel;

  @override
  State<ParcelForm> createState() => _ParcelFormState();
}

class _ParcelFormState extends State<ParcelForm> {
  final _form = GlobalKey<FormState>();
  late final p = widget.parcel;
  late final _number = TextEditingController(text: p?.number);
  late final _area = TextEditingController(
    text: p == null ? '' : formatHectares(p!.area),
  );
  late final _precinct = TextEditingController(text: p?.precinct);
  late final _commune = TextEditingController(text: p?.commune);
  late final _cadastral = TextEditingController(text: p?.cadastralId);
  late final _name = TextEditingController(text: p?.name);

  @override
  void dispose() {
    for (final c in [_number, _area, _precinct, _commune, _cadastral, _name]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _duplicate() => widget.farm.parcels.any(
    (other) =>
        other.id != p?.id &&
        other.number == _number.text.trim() &&
        other.precinct.toLowerCase() == _precinct.text.trim().toLowerCase(),
  );

  void _save() {
    if (!_form.currentState!.validate()) return;
    widget.farm.saveParcel(
      Parcel(
        id: p?.id ?? Store.newId(),
        number: _number.text.trim(),
        area: parseHectares(_area.text)!,
        precinct: _precinct.text.trim(),
        commune: _commune.text.trim(),
        cadastralId: _cadastral.text.trim(),
        name: _name.text.trim(),
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final farm = widget.farm;
    if (!farm.canDeleteParcel(p!.id)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('parcel.in_use'))));
      return;
    }
    final yes = await confirm(
      context,
      t('action.delete'),
      t('action.confirm_delete', {'name': p!.number}),
      t('action.delete'),
    );
    if (!yes || !mounted) return;
    farm.deleteParcel(p!.id);
    Navigator.pop(context);
  }

  Widget _field(
    TextEditingController c,
    String label, {
    String? Function(String)? check,
    TextInputType? keyboard,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: c,
      keyboardType: keyboard,
      decoration: InputDecoration(labelText: t(label)),
      validator: check == null ? null : (v) => check(v!.trim()),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t(p == null ? 'parcel.add' : 'parcel.edit'))),
    body: Form(
      key: _form,
      child: PageBody(
        children: [
          _field(
            _number,
            'parcel.number',
            check: (v) => v.isEmpty
                ? t('error.required')
                : _duplicate()
                ? t('parcel.duplicate')
                : null,
          ),
          _field(
            _area,
            'parcel.area',
            keyboard: const TextInputType.numberWithOptions(decimal: true),
            check: (v) => parseHectares(v) == null ? t('error.area') : null,
          ),
          _field(_precinct, 'parcel.precinct'),
          _field(_commune, 'parcel.commune'),
          _field(_cadastral, 'parcel.cadastral_id'),
          _field(_name, 'parcel.name'),
          FilledButton(onPressed: _save, child: Text(t('action.save'))),
          if (p != null) ...[
            gap,
            OutlinedButton(onPressed: _delete, child: Text(t('action.delete'))),
          ],
        ],
      ),
    ),
  );
}
