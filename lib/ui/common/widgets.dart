import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/fields/models.dart' show formatDate;
import '../../l10n/strings.dart';
import 'kit.dart';

export '../../domain/fields/models.dart' show formatDate;

/// Scrolling page body with a readable width on wide screens.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.maxWidth = 720});

  final double maxWidth;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      // room below for the round button of the bottom bar
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Appear(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    ),
  );
}

const gap = SizedBox(height: 12);

/// A long list shown a part at a time, so that years of entries do not slow
/// the page down.
class Paged<T> extends StatefulWidget {
  const Paged({super.key, required this.items, required this.builder});

  static const step = 40;

  final List<T> items;
  final Widget Function(T item) builder;

  @override
  State<Paged<T>> createState() => _PagedState<T>();
}

class _PagedState<T> extends State<Paged<T>> {
  var _shown = Paged.step;

  @override
  Widget build(BuildContext context) {
    final rest = widget.items.length - _shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in widget.items.take(_shown)) widget.builder(item),
        if (rest > 0)
          TextButton(
            onPressed: () => setState(() => _shown += Paged.step),
            child: Text(t('list.more', {'n': rest})),
          ),
      ],
    );
  }
}

class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.clearable = true,
    this.error,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool clearable;
  final String? error;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () async {
      final picked = await showDatePicker(
        context: context,
        initialDate: value ?? DateTime.now(),
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      if (picked != null) onChanged(picked);
    },
    child: InputDecorator(
      isEmpty: value == null,
      decoration: InputDecoration(
        labelText: label,
        errorText: error,
        suffixIcon: clearable && value != null
            ? IconButton(
                tooltip: t('action.clear'),
                icon: const Icon(Icons.clear),
                onPressed: () => onChanged(null),
              )
            : const Icon(Icons.calendar_today),
      ),
      child: Text(value == null ? '' : formatDate(value!)),
    ),
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String question,
  String action,
) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      // a long list of changes has to fit a small screen
      scrollable: true,
      title: Text(title),
      content: Text(question),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(t('action.cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// Areas and yields: digits with a decimal comma or point.
const decimalKeyboard = TextInputType.numberWithOptions(decimal: true);
final decimalInput = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];

/// A text field that offers [options] matching what has been typed.
class SuggestField extends StatefulWidget {
  const SuggestField({
    super.key,
    required this.controller,
    required this.label,
    required this.options,
    this.onChanged,
    this.validator,
    this.capitalization = TextCapitalization.sentences,
    this.search,
    this.onSubmitted,
    this.suffix,
    this.error,
  });

  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;
  final String? error;

  final TextEditingController controller;
  final String label;
  final List<String> options;
  final ValueChanged<String>? onChanged;
  final FormFieldValidator<String>? validator;
  final TextCapitalization capitalization;

  /// More matches from a large source, listed after [options].
  final List<String> Function(String typed)? search;

  @override
  State<SuggestField> createState() => _SuggestFieldState();
}

class _SuggestFieldState extends State<SuggestField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawAutocomplete<String>(
    textEditingController: widget.controller,
    focusNode: _focus,
    optionsBuilder: (value) {
      final typed = value.text.trim().toLowerCase();
      return {
        ...widget.options.where((o) => o.toLowerCase().contains(typed)),
        ...?widget.search?.call(typed),
      }.where((o) => o.toLowerCase() != typed);
    },
    onSelected: (v) => widget.onChanged?.call(v),
    fieldViewBuilder: (context, controller, focus, submit) => TextFormField(
      controller: controller,
      focusNode: focus,
      textCapitalization: widget.capitalization,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: widget.label,
        errorText: widget.error,
        suffixIcon: widget.suffix,
      ),
      onFieldSubmitted: widget.onSubmitted,
      onChanged: widget.onChanged,
      validator: widget.validator,
    ),
    optionsViewBuilder: (context, select, options) => Align(
      alignment: Alignment.topLeft,
      child: Material(
        elevation: 4,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220, maxWidth: 340),
          child: ListView(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            children: [
              for (final o in options)
                ListTile(title: Text(o), onTap: () => select(o)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The fields filled in rarely, folded under one line. They stay alive, so
/// that their checks still run; open [controller] when one of them fails.
class MoreData extends StatelessWidget {
  const MoreData({
    super.key,
    required this.children,
    this.controller,
    this.open = false,
  });

  final List<Widget> children;
  final ExpansibleController? controller;
  final bool open;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: ExpansionTile(
      controller: controller,
      initiallyExpanded: open,
      maintainState: true,
      title: Text(t('form.more')),
      childrenPadding: const EdgeInsets.only(top: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      shape: const Border(),
      collapsedShape: const Border(),
      children: children,
    ),
  );
}
