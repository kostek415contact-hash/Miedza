import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
import '../common/widgets.dart' show PageBody, formatDate;

/// A card with a title, as on the mockups of the server screens: white, green
/// for how things stand, sandy for what needs a look.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    this.title,
    this.trailing,
    required this.children,
    this.warn = false,
    this.good = false,
  });

  final String? title;

  /// Stands at the end of the line of the title.
  final Widget? trailing;
  final List<Widget> children;
  final bool warn, good;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final heading = title == null
        ? null
        : Text(
            title!,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          );
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: warn
          ? colors.tertiaryContainer
          : good
          ? colors.secondaryContainer
          : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (heading != null && trailing != null)
              Row(
                children: [
                  Expanded(child: heading),
                  trailing!,
                ],
              )
            else
              ?heading,
            ...children,
          ],
        ),
      ),
    );
  }
}

/// From this width the server screens show a menu at the side and columns.
const wideLayout = 1000.0;

/// Cards in columns side by side when [wide], otherwise one under another.
class Columns extends StatelessWidget {
  const Columns({super.key, required this.wide, required this.columns});

  final bool wide;
  final List<List<Widget>> columns;

  @override
  Widget build(BuildContext context) {
    if (!wide) return PageBody(children: [for (final c in columns) ...c]);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14,
        children: [
          for (final c in columns)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: c,
              ),
            ),
        ],
      ),
    );
  }
}

/// Buttons side by side, of equal width.
Widget side(List<Widget> buttons) =>
    Row(spacing: 8, children: [for (final b in buttons) Expanded(child: b)]);

/// Small grey text under a value or a button.
Widget hint(BuildContext context, String text) => Text(
  text,
  style: TextStyle(
    fontSize: 13,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  ),
);

/// A list to choose from, raised from the bottom.
Future<T?> choose<T>(
  BuildContext context,
  String title,
  List<({T value, String label, String? detail})> options,
) => showModalBottomSheet<T>(
  context: context,
  showDragHandle: true,
  builder: (sheet) => ListView(
    shrinkWrap: true,
    children: [
      ListTile(title: Text(title)),
      for (final o in options)
        ListTile(
          title: Text(o.label),
          subtitle: o.detail == null ? null : Text(o.detail!),
          onTap: () => Navigator.pop(sheet, o.value),
        ),
    ],
  ),
);

Widget line(String label, String value) => Row(
  children: [
    Expanded(child: Text(label)),
    Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
  ],
);

String sizeText(num bytes) {
  var v = bytes.toDouble();
  var unit = 0;
  while (v >= 1024 && unit < 3) {
    v /= 1024;
    unit++;
  }
  final text = unit == 0 || v >= 100
      ? v.round().toString()
      : v.toStringAsFixed(1).replaceAll('.', ',');
  return '$text ${const ['B', 'KB', 'MB', 'GB'][unit]}';
}

String timeText(num seconds) {
  final d = DateTime.fromMillisecondsSinceEpoch(seconds.toInt() * 1000);
  return '${formatDate(d)}, ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
}

Future<bool> sure(BuildContext context, String question, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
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
    ) ??
    false;
