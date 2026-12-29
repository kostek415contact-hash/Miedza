import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
import '../widgets.dart' show formatDate;

/// A card with a title, as on the mockups of the server screens.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    this.title,
    required this.children,
    this.warn = false,
  });

  final String? title;
  final List<Widget> children;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: warn ? theme.colorScheme.tertiaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (title != null) Text(title!, style: theme.textTheme.titleMedium),
            ...children,
          ],
        ),
      ),
    );
  }
}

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
