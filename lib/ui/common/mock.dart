import 'package:material_ui/material_ui.dart';

/// The parts the screens of the mockups are made of.

const _round = BorderRadius.all(Radius.circular(16));

/// The name of a group of things on a screen.
class Head extends StatelessWidget {
  const Head(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 8, 0, 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
    ),
  );
}

/// One thing of a list: its name, a line under it and a value on the right.
class InfoCard extends StatelessWidget {
  const InfoCard({
    super.key,
    required this.title,
    this.sub,
    this.trailing,
    this.leading,
    this.onTap,
    this.warn = false,
  });

  final String title;
  final String? sub, trailing;
  final Widget? leading;
  final VoidCallback? onTap;

  /// Something to look at.
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: warn ? colors.tertiaryContainer : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: _round,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (sub != null && sub!.isNotEmpty)
                      Text(
                        sub!,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 10),
                Text(
                  trailing!,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Buttons side by side, as many in a row as [columns] says, equally high.
class Pairs extends StatelessWidget {
  const Pairs({super.key, required this.children, this.columns = 2});

  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      for (var i = 0; i < children.length; i += columns)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              for (var j = i; j < i + columns; j++)
                Expanded(
                  child: j < children.length ? children[j] : const SizedBox(),
                ),
            ],
          ),
        ),
    ],
  );
}

/// A low button with its icon before the words.
class RowButton extends StatelessWidget {
  const RowButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Widget icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(56),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    onPressed: onTap,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        icon,
        const SizedBox(width: 8),
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    ),
  );
}

/// A link to the less frequent: "Dane zwierzęcia ›".
class LinkRow extends StatelessWidget {
  const LinkRow({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      onPressed: onTap,
      child: Text('$label ›', style: const TextStyle(fontSize: 16)),
    ),
  );
}

/// What the screen holds beyond the daily things, folded.
class Fold extends StatelessWidget {
  const Fold({
    super.key,
    required this.title,
    required this.children,
    this.open = false,
  });

  /// Unfolded from the start.
  final bool open;

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    initiallyExpanded: open,
    title: Text(
      title,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
    ),
    shape: const Border(),
    collapsedShape: const Border(),
    tilePadding: const EdgeInsets.symmetric(horizontal: 2),
    childrenPadding: const EdgeInsets.only(top: 4, bottom: 8),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );
}

/// A window wide enough for two columns.
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

/// Two columns in a wide window, one after the other on a phone.
List<Widget> split(
  BuildContext context,
  List<Widget> left,
  List<Widget> right,
) => isWide(context)
    ? [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 14,
          children: [
            for (final column in [left, right])
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: column,
                ),
              ),
          ],
        ),
      ]
    : [...left, ...right];
