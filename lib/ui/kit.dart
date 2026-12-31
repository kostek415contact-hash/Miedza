import 'dart:math' show pi, sin;

import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../l10n/strings.dart';
import 'demo_shell.dart';
import 'guide_page.dart';
import 'tour_screens.dart';

/// Steps of the guide of each screen: the marked part and its two texts.
const tours = <String, List<String>>{
  'start': ['start.today', 'start.wheel', 'nav'],
  'fields': ['fields.map', 'fields.see', 'fields.add', 'nav'],
  'parcel': ['parcel.number', 'parcel.fetch', 'form.next'],
  'spray': ['spray.crop', 'spray.product', 'spray.date', 'form.next'],
  'barn': [
    'barn.buildings',
    'barn.plan',
    'barn.moves',
    'barn.search',
    'barn.tools',
    'barn.menu',
    'nav',
  ],
  'animal': ['animal.head', 'animal.place'],
  'milk': ['milk.kind', 'milk.date', 'milk.value', 'form.next'],
  'stock': ['stock.add', 'stock.list', 'nav'],
};

/// Which screen's guide is to start by itself on the made-up farm.
class TourAuto extends InheritedWidget {
  const TourAuto({super.key, required this.next, required super.child});

  final TourRequest next;

  @override
  bool updateShouldNotify(TourAuto old) => false;
}

class TourRequest {
  TourRequest(this.farm, this.tour);

  /// The made-up farm of the example.
  final Farm farm;

  /// Empty once the guide has started.
  String tour;
}

/// Marks a part of a screen the guide can point at.
class TourMark extends StatelessWidget {
  const TourMark(this.id, {super.key, required this.child});

  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Where the marked parts of the page of [context] are on the screen.
Map<String, Element> _marks(BuildContext context) {
  final found = <String, Element>{};
  void walk(Element element) {
    if (element.widget case final Offstage hidden when hidden.offstage) return;
    if (element.widget case final TourMark mark) found[mark.id] = element;
    element.visitChildren(walk);
  }

  (ModalRoute.of(context)?.subtreeContext as Element?)?.visitChildren(walk);
  return found;
}

/// What the card of the guide can lead to.
enum _Then { demo, screens, topics }

/// The button that starts the guide of one screen.
class TourButton extends StatefulWidget {
  const TourButton(this.tour, {super.key, required this.farm});

  final String tour;
  final Farm farm;

  @override
  State<TourButton> createState() => _TourButtonState();
}

class _TourButtonState extends State<TourButton> {
  TourRequest? _demo;

  @override
  void initState() {
    super.initState();
    _demo = context.getInheritedWidgetOfExactType<TourAuto>()?.next;
    final demo = _demo;
    if (demo == null || demo.tour != widget.tour) return;
    demo.tour = '';
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // after the screen has slid in
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (mounted) await _start();
    });
  }

  Future<void> _start() async {
    final marks = _marks(context);
    final steps = [
      for (final id in tours[widget.tour]!)
        if (marks[id] case final element?) (id, element),
    ];
    if (steps.isEmpty) return;
    final then = await Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<_Then>(
        opaque: false,
        pageBuilder: (_, _, _) => _Tour(steps, example: _demo != null),
      ),
    );
    if (!mounted) return;
    switch (then) {
      case null:
        return;
      case _Then.demo:
        _example(widget.tour);
      case _Then.screens:
        await _screens();
      case _Then.topics:
        await Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => GuidePage(farm: widget.farm)),
        );
    }
  }

  /// Opens a screen over the made-up farm and shows its guide there.
  void _example(String tour) {
    final demo = _demo;
    final page = tourScreens[tour]!;
    demo?.tour = tour;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => demo == null
            ? DemoShell(page: page, tour: tour)
            : ListenableBuilder(
                listenable: demo.farm,
                builder: (_, _) => page(demo.farm),
              ),
      ),
    );
  }

  Future<void> _screens() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(t('tour.screens_about'))),
            for (final id in tourScreens.keys)
              ListTile(
                title: Text(t('tour.screen.$id')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, id),
              ),
          ],
        ),
      ),
    );
    if (chosen != null && mounted) _example(chosen);
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: t('tour.open'),
    icon: const Icon(Icons.help_outline, size: 30),
    onPressed: _start,
  );
}

/// Darkens the screen but the part talked about.
class _Tour extends StatefulWidget {
  const _Tour(this.steps, {required this.example});

  final List<(String, Element)> steps;

  /// Shown over the made-up farm already.
  final bool example;

  @override
  State<_Tour> createState() => _TourState();
}

class _TourState extends State<_Tour> {
  var _at = 0;
  Rect? _rect;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _show());
  }

  Future<void> _show() async {
    final element = widget.steps[_at].$2;
    if (!element.mounted) return;
    if (Scrollable.maybeOf(element) != null) {
      await Scrollable.ensureVisible(element, alignment: 0.2);
    }
    if (!mounted || !element.mounted) return;
    final box = element.renderObject as RenderBox;
    setState(() => _rect = box.localToGlobal(Offset.zero) & box.size);
  }

  void _go(int step) {
    if (step >= widget.steps.length) return Navigator.pop(context);
    setState(() => _at = step);
    _show();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final colors = Theme.of(context).colorScheme;
    final rect = _rect?.inflate(6);
    final id = widget.steps[_at].$1;
    final still = MediaQuery.disableAnimationsOf(context);
    final duration = Duration(milliseconds: still ? 0 : 350);
    // the card stands on the side of the screen with more room
    final below = rect == null || rect.center.dy < size.height / 2;
    final card = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t('tour.count', {'n': _at + 1, 'of': widget.steps.length})),
            Text(
              t('tour.$id.title'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(t('tour.$id.text'), style: const TextStyle(fontSize: 17)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        _at == 0 ? Navigator.pop(context) : _go(_at - 1),
                    child: Text(t(_at == 0 ? 'tour.close' : 'tour.previous')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _go(_at + 1),
                    child: Text(
                      t(
                        _at == widget.steps.length - 1
                            ? 'tour.done'
                            : 'tour.next',
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                if (!widget.example)
                  TextButton(
                    onPressed: () => Navigator.pop(context, _Then.demo),
                    child: Text(t('tour.example')),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(context, _Then.screens),
                  child: Text(t('tour.screens')),
                ),
                if (!widget.example)
                  TextButton(
                    onPressed: () => Navigator.pop(context, _Then.topics),
                    child: Text(t('tour.topics')),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: TweenAnimationBuilder<Rect?>(
              tween: RectTween(
                end: rect ?? (size.center(Offset.zero) & Size.zero),
              ),
              duration: duration,
              curve: Curves.easeOutCubic,
              builder: (_, hole, _) =>
                  CustomPaint(painter: _Spot(hole!, colors.tertiary)),
            ),
          ),
          AnimatedPositioned(
            duration: duration,
            curve: Curves.easeOutCubic,
            left: 0,
            right: 0,
            top: below
                ? ((rect?.bottom ?? size.height / 3) + 12).clamp(
                    12,
                    size.height - 360,
                  )
                : null,
            bottom: below
                ? null
                : (size.height - rect.top + 12).clamp(12, size.height - 360),
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: card,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Spot extends CustomPainter {
  _Spot(this.hole, this.ring);

  final Rect hole;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final around = RRect.fromRectAndRadius(hole, const Radius.circular(18));
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRRect(around),
      Paint()..color = const Color(0xB0000000),
    );
    canvas.drawRRect(
      around,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(0xFFFFC93C),
    );
  }

  @override
  bool shouldRepaint(_Spot old) => old.hole != hole;
}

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
