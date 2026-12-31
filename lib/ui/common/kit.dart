import 'dart:math' show pi, sin;

import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';

export '../guide/tour.dart';

/// Slides its child in once, when the screen appears.
class Appear extends StatelessWidget {
  const Appear({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 280,
    ),
    curve: Curves.easeOutCubic,
    child: child,
    builder: (_, v, child) => Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: child),
    ),
  );
}

/// A named group on its own ground, so that neighbours do not run together.
class Group extends StatelessWidget {
  const Group({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          colors.primary.withValues(alpha: 0.13),
          colors.surface,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              title,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// A long explanation, folded until asked for.
class Explain extends StatelessWidget {
  const Explain({super.key, required this.children, this.title});

  final List<Widget> children;
  final String? title;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text(
      title ?? t('explain.why'),
      style: TextStyle(
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
    shape: const Border(),
    collapsedShape: const Border(),
    tilePadding: const EdgeInsets.symmetric(horizontal: 4),
    childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );
}

/// One step of a form filled on a phone. Hidden steps stay alive with their
/// own [form], so that nothing typed is lost and saving checks them all.
class StepPane extends StatelessWidget {
  const StepPane({
    super.key,
    required this.form,
    required this.visible,
    required this.children,
  });

  final GlobalKey<FormState> form;
  final bool visible;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Visibility(
    visible: visible,
    maintainState: true,
    child: Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// A phone screen is too narrow for a whole long form at once.
bool inSteps(BuildContext context) => MediaQuery.sizeOf(context).width < 600;

/// Checks every step and returns the first that does not pass, or null.
int? firstWrongStep(List<GlobalKey<FormState>> forms) {
  int? first;
  for (var i = 0; i < forms.length; i++) {
    if (!forms[i].currentState!.validate()) first ??= i;
  }
  return first;
}

/// "Step 2 of 3" with a bar.
class StepBar extends StatelessWidget {
  const StepBar({super.key, required this.current, required this.count});

  final int current, count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          for (var i = 0; i < count; i++)
            Expanded(
              child: AnimatedContainer(
                duration: Duration(
                  milliseconds: MediaQuery.disableAnimationsOf(context)
                      ? 0
                      : 250,
                ),
                height: 8,
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  color: i <= current
                      ? colors.primary
                      : colors.onSurface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          Text(t('step.of', {'n': current + 1, 'of': count})),
        ],
      ),
    );
  }
}

/// Swells [beats] times and then rests, so that nothing moves for ever.
class Pulse extends StatelessWidget {
  const Pulse({super.key, required this.child, this.beats = 4});

  final Widget child;
  final int beats;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: beats.toDouble()),
          duration: Duration(milliseconds: 1100 * beats),
          child: child,
          builder: (_, v, child) => Transform.scale(
            scale: 1 + 0.07 * sin((v % 1) * pi),
            child: child,
          ),
        );
}

/// A short swing of a picture as it appears.
class Wiggle extends StatelessWidget {
  const Wiggle({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 800),
          child: child,
          builder: (_, v, child) => Transform.rotate(
            // two swings, each smaller than the one before
            angle: 0.22 * (1 - v) * sin(v * 4 * pi),
            child: child,
          ),
        );
}
