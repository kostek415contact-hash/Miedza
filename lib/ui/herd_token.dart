part of 'herd_plan.dart';

/// One animal on the plan: tap to open, hold to drag.
class _Token extends StatefulWidget {
  const _Token({
    required this.animal,
    required this.sick,
    required this.pressing,
    required this.highlighted,
    required this.dimmed,
    required this.onTap,
  });

  final Animal animal;
  final bool sick, pressing, highlighted, dimmed;
  final VoidCallback onTap;

  @override
  State<_Token> createState() => _TokenState();
}

class _TokenState extends State<_Token> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final Animal animal = widget.animal;
    final sick = widget.sick;
    final highlighted = widget.highlighted;
    final dimmed = widget.dimmed;
    final colors = Theme.of(context).colorScheme;
    final lost =
        animal.tagState == TagState.lost || animal.tagState == TagState.ordered;
    final ink = widget.pressing ? colors.onTertiary : colors.onSurface;
    final box = Container(
      width: 82,
      height: 92,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: widget.pressing
            ? colors.tertiary
            : sick
            ? colors.tertiaryContainer
            : colors.surface,
        border: Border.all(
          color: highlighted || lost
              ? colors.tertiary
              : _hover
              ? colors.primary
              : colors.onSurface,
          width: highlighted
              ? 4
              : _hover || lost
              ? 3
              : 1.5,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Stack(
        children: [
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FarmIcon(kindIcon(animal.kind), size: 36, color: ink),
                const SizedBox(height: 2),
                Text(
                  animal.kind.group
                      ? t('herd.heads', {'count': animal.count})
                      : animal.name.isNotEmpty
                      ? animal.name
                      : shortTag(animal.tag),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
          if (sick || lost)
            Positioned(
              top: 0,
              right: 4,
              child: Text(
                '!',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: ink,
                ),
              ),
            ),
        ],
      ),
    );
    // a mouse drags at once; a finger has to hold, so that the page scrolls
    final mouse = switch (defaultTargetPlatform) {
      TargetPlatform.linux ||
      TargetPlatform.windows ||
      TargetPlatform.macOS => true,
      _ => false,
    };
    final child = InkWell(
      key: ValueKey('animal ${animal.id}'),
      mouseCursor: mouse ? SystemMouseCursors.grab : null,
      borderRadius: BorderRadius.circular(10),
      onTap: widget.onTap,
      onHover: (v) => setState(() => _hover = v),
      child: sick ? Pulse(child: box) : box,
    );
    final feedback = Material(color: Colors.transparent, child: box);
    final left = Opacity(opacity: 0.3, child: box);
    return Opacity(
      opacity: dimmed ? 0.3 : 1,
      child: mouse
          ? Draggable<String>(
              data: animal.id,
              feedback: feedback,
              childWhenDragging: left,
              child: child,
            )
          : LongPressDraggable<String>(
              data: animal.id,
              feedback: feedback,
              childWhenDragging: left,
              child: child,
            ),
    );
  }
}
