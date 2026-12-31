import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../l10n/strings.dart';
import '../home/demo_shell.dart';
import 'tour_screens.dart';

/// A step of a guide: the marked part it talks about and, sometimes, the
/// screen behind that part, which is gone through before the next step.
typedef TourStep = (String mark, String? into);

/// Steps of the guide of each screen.
const tours = <String, List<TourStep>>{
  'start': [
    ('start.today', 'deadlines'),
    ('start.wheel', 'spray'),
    ('nav.fields', 'fields'),
    ('nav.barn', 'barn'),
    ('nav.stock', 'stock'),
    ('nav.more', 'more'),
  ],
  'fields': [
    ('fields.map', 'map'),
    ('fields.open_map', 'map'),
    ('fields.rotation', 'rotation'),
    ('fields.journal', 'journal'),
    ('fields.soil', 'soil'),
    ('fields.organise', null),
    ('fields.parcel', 'parcel'),
    ('fields.crop', null),
    ('nav', null),
  ],
  'map': [('map.layers', null), ('map.map', null), ('map.pick', null)],
  'rotation': [
    ('rotation.season', null),
    ('rotation.years', null),
    ('rotation.notes', null),
  ],
  'journal': [
    ('journal.filter', null),
    ('journal.list', null),
    ('journal.export', null),
  ],
  'soil': [('soil.add', null), ('soil.list', null)],
  'parcel': [
    ('parcel.number', null),
    ('parcel.fetch', null),
    ('form.next', null),
  ],
  'spray': [
    ('spray.crop', null),
    ('spray.product', null),
    ('spray.date', null),
    ('form.next', null),
  ],
  'barn': [
    ('barn.buildings', null),
    ('barn.plan', 'animal'),
    ('barn.moves', null),
    ('barn.search', null),
    ('barn.tools', 'milk'),
    ('barn.menu', 'movelist'),
    ('nav', null),
  ],
  'animal': [
    ('animal.head', null),
    ('animal.actions', null),
    ('animal.place', null),
  ],
  'milk': [
    ('milk.kind', null),
    ('milk.date', null),
    ('milk.value', null),
    ('form.next', null),
  ],
  'movelist': [('movelist.list', null), ('movelist.form', null)],
  'stock': [
    ('stock.add', null),
    ('stock.papers', 'documents'),
    ('stock.money', 'profit'),
    ('stock.list', null),
    ('nav', null),
  ],
  'documents': [('paper.list', null), ('paper.add', null)],
  'profit': [('profit.season', null), ('profit.left', null)],
  'deadlines': [('due.filter', null), ('due.list', null), ('due.links', null)],
  'more': [
    ('more.daily', null),
    ('more.farm', null),
    ('more.app', null),
    ('more.tools', null),
  ],
};

/// Marks a part of a screen the guide can point at.
class TourMark extends StatelessWidget {
  const TourMark(this.id, {super.key, required this.child});

  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Where the marked parts of [route] are on the screen.
Map<String, Element> _marks(ModalRoute<dynamic> route) {
  final found = <String, Element>{};
  void walk(Element element) {
    if (element.widget case final Offstage hidden when hidden.offstage) return;
    if (element.widget case final TourMark mark) found[mark.id] = element;
    element.visitChildren(walk);
  }

  (route.subtreeContext as Element?)?.visitChildren(walk);
  return found;
}

/// How the card of the guide was left: the screen is done, the whole guide is
/// over, or the screen behind step [into] is to be shown.
class _Left {
  const _Left.done() : end = false, into = null;
  const _Left.end() : end = true, into = null;
  const _Left.visit(this.into) : end = false;

  final bool end;
  final int? into;
}

/// Goes through the guide of [tour] on [route] of the made-up [demo] farm, and
/// through the screens it leads to. False when the user ended it.
Future<bool> runTour(
  ModalRoute<dynamic> route,
  Farm demo,
  String tour, [
  List<String> path = const [],
]) async {
  final here = [...path, tour];
  final marks = _marks(route);
  // a screen is gone through once, from the first part which leads there
  final led = {...here};
  final steps = [
    for (final (id, into) in tours[tour]!)
      if (marks[id] case final element?)
        (id, element, into != null && led.add(into) ? into : null),
  ];
  var at = 0;
  while (at < steps.length) {
    final navigator = route.navigator;
    if (navigator == null || !navigator.mounted) return false;
    final left = await Navigator.of(navigator.context, rootNavigator: true)
        .push(
          PageRouteBuilder<_Left>(
            opaque: false,
            pageBuilder: (_, _, _) => _Tour(steps, from: at, path: here),
          ),
        );
    if (left == null || left.end) return false;
    final into = left.into;
    if (into == null) return true;
    final target = steps[into].$3!;
    final page = tourScreens[target]!;
    final next = MaterialPageRoute<void>(
      builder: (_) =>
          ListenableBuilder(listenable: demo, builder: (_, _) => page(demo)),
    );
    if (!navigator.mounted) return false;
    navigator.push(next);
    // after the screen has slid in
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!navigator.mounted || !await runTour(next, demo, target, here)) {
      return false;
    }
    if (!navigator.mounted) return false;
    navigator.pop();
    await Future<void>.delayed(const Duration(milliseconds: 350));
    at = into + 1;
  }
  return true;
}

/// The button that starts the guide of one screen. It is always shown over
/// made-up records, so that anything can be tried.
class TourButton extends StatelessWidget {
  const TourButton(this.tour, {super.key, required this.farm});

  final String tour;
  final Farm farm;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: t('tour.open'),
    icon: const Icon(Icons.help_outline, size: 30),
    onPressed: () {
      final demo = context.getInheritedWidgetOfExactType<InDemo>();
      if (demo != null) {
        runTour(ModalRoute.of(context)!, demo.farm, tour);
      } else {
        startTour(context, tour);
      }
    },
  );
}

/// Opens the example and goes through the guide of [tour] there.
void startTour(BuildContext context, String tour) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<void>(builder: (_) => DemoShell(tour: tour)));

/// Darkens the screen but the part talked about.
class _Tour extends StatefulWidget {
  const _Tour(this.steps, {required this.from, required this.path});

  final List<(String, Element, String?)> steps;
  final int from;

  /// The screens gone through to get here, this one last.
  final List<String> path;

  @override
  State<_Tour> createState() => _TourState();
}

class _TourState extends State<_Tour> {
  late var _at = widget.from;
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
    if (step >= widget.steps.length) {
      return Navigator.pop(context, const _Left.done());
    }
    setState(() => _at = step);
    _show();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final colors = Theme.of(context).colorScheme;
    final rect = _rect?.inflate(6);
    final (id, _, into) = widget.steps[_at];
    final inside = widget.path.length > 1;
    final still = MediaQuery.disableAnimationsOf(context);
    final duration = Duration(milliseconds: still ? 0 : 350);
    // the card stands at the end of the screen away from the part
    final below = rect == null || rect.center.dy < size.height / 2;
    final last = _at == widget.steps.length - 1;
    final card = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.path.map((s) => t('tour.screen.$s')).join(' › ')),
            Text(t('tour.count', {'n': _at + 1, 'of': widget.steps.length})),
            Text(
              t('tour.$id.title'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(t('tour.$id.text'), style: const TextStyle(fontSize: 17)),
            const SizedBox(height: 12),
            Row(
              spacing: 10,
              children: [
                if (_at > 0)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _go(_at - 1),
                      child: Text(t('tour.previous')),
                    ),
                  ),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('tour next'),
                    onPressed: () => into != null
                        ? Navigator.pop(context, _Left.visit(_at))
                        : _go(_at + 1),
                    child: Text(
                      t(
                        into != null
                            ? 'tour.enter'
                            : !last
                            ? 'tour.next'
                            : inside
                            ? 'tour.back'
                            : 'tour.done',
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                if (into != null)
                  TextButton(
                    onPressed: () => _go(_at + 1),
                    child: Text(t('tour.stay')),
                  ),
                if (inside && !last)
                  TextButton(
                    onPressed: () => Navigator.pop(context, const _Left.done()),
                    child: Text(t('tour.skip')),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(context, const _Left.end()),
                  child: Text(t('tour.end')),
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
          Positioned.fill(
            child: SafeArea(
              child: AnimatedAlign(
                duration: duration,
                curve: Curves.easeOutCubic,
                alignment: below ? Alignment.bottomCenter : Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(10),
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
