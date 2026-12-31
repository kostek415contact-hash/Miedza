part of 'start_page.dart';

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
