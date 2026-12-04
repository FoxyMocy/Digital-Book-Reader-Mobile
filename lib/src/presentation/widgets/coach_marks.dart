import 'package:flutter/material.dart';

import '../localization/app_strings.dart';
import '../theme/eink_theme.dart';

/// One step of a feature tour: a spotlight on [target] with an explanation card.
/// With no [target] the card is centered (for gestures that have no button).
class CoachMarkStep {
  const CoachMarkStep({this.target, required this.title, required this.body, this.illustration});

  final GlobalKey? target;
  final String title;
  final String body;
  final Widget? illustration;
}

/// Shows [steps] as a full-screen coach-mark tour. Completes when the user finishes,
/// skips, or presses back. Steps whose target isn't on screen are left out.
/// No animations: every step is drawn in one frame (e-ink friendly).
Future<void> showCoachMarks(BuildContext context, List<CoachMarkStep> steps) {
  final visible = [
    for (final s in steps)
      if (s.target == null || s.target!.currentContext != null) s,
  ];
  if (visible.isEmpty) return Future.value();
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, _, _) => _CoachMarkOverlay(steps: visible),
    ),
  );
}

class _CoachMarkOverlay extends StatefulWidget {
  const _CoachMarkOverlay({required this.steps});

  final List<CoachMarkStep> steps;

  @override
  State<_CoachMarkOverlay> createState() => _CoachMarkOverlayState();
}

/// Below this the card would show little more than its buttons.
const _minCardHeight = 200.0;

class _CoachMarkOverlayState extends State<_CoachMarkOverlay> {
  int _index = 0;

  CoachMarkStep get _step => widget.steps[_index];

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  /// Scrolls the target into view, then redraws once its position has settled.
  void _reveal() {
    final ctx = _step.target?.currentContext;
    if (ctx != null) Scrollable.ensureVisible(ctx, alignment: 0.5);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  void _next() {
    if (_index == widget.steps.length - 1) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _index++);
    _reveal();
  }

  /// The target's rectangle in this overlay's coordinates, or null if it is gone.
  Rect? _targetRect() {
    final box = _step.target?.currentContext?.findRenderObject();
    final overlay = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached || overlay is! RenderBox) return null;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    return (topLeft & box.size).inflate(8);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final padding = MediaQuery.paddingOf(context);
    final hole = _targetRect();
    final last = _index == widget.steps.length - 1;

    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final cardWidth = (size.width - 32).clamp(0.0, 380.0);

          final card = _CoachCard(
            step: _step,
            counter: strings.tourStep(_index + 1, widget.steps.length),
            skip: last ? null : TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(strings.tourSkip)),
            next: FilledButton(onPressed: _next, child: Text(last ? strings.tourDone : strings.tourNext)),
          );

          Widget placed;
          if (hole == null) {
            placed = Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: cardWidth, maxHeight: size.height - padding.vertical - 32),
                child: card,
              ),
            );
          } else {
            // Put the card on whichever side of the spotlight has more room. When neither side
            // fits a readable card (tall target on a short screen), pin it to the far screen
            // edge instead, even if it covers part of the target.
            final spaceBelow = size.height - hole.bottom - padding.bottom - 16;
            final spaceAbove = hole.top - padding.top - 16;
            final below = spaceBelow >= spaceAbove;
            final room = below ? spaceBelow : spaceAbove;
            final fits = room >= _minCardHeight;
            final left = (hole.center.dx - cardWidth / 2).clamp(16.0, size.width - cardWidth - 16);
            final box = ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: cardWidth,
                maxHeight: fits ? room - 8 : (size.height - padding.vertical) / 2,
              ),
              child: card,
            );
            if (!fits) {
              placed = below
                  ? Positioned(left: left, width: cardWidth, bottom: padding.bottom + 16, child: box)
                  : Positioned(left: left, width: cardWidth, top: padding.top + 16, child: box);
            } else {
              placed = below
                  ? Positioned(left: left, width: cardWidth, top: hole.bottom + 12, child: box)
                  : Positioned(left: left, width: cardWidth, bottom: size.height - hole.top + 12, child: box);
            }
          }

          // System back pops the route, which ends (skips) the tour.
          return Stack(
            children: [
              // Blocks taps on the app underneath; tapping the dimmed area moves on.
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _next,
                  child: CustomPaint(painter: _SpotlightPainter(hole)),
                ),
              ),
              placed,
            ],
          );
        },
      ),
    );
  }
}

class _CoachCard extends StatelessWidget {
  const _CoachCard({required this.step, required this.counter, required this.skip, required this.next});

  final CoachMarkStep step;
  final String counter;
  final Widget? skip;
  final Widget next;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Only the text scrolls when space is tight; the buttons always stay visible.
            Flexible(
              child: SingleChildScrollView(
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(counter, style: textTheme.labelSmall),
                      const SizedBox(height: 4),
                      Text(step.title, style: textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Text(step.body, style: textTheme.bodyMedium),
                      if (step.illustration != null) ...[
                        const SizedBox(height: 12),
                        step.illustration!,
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              overflowAlignment: OverflowBarAlignment.end,
              children: [?skip, next],
            ),
          ],
        ),
      ),
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  _SpotlightPainter(this.hole);

  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Path()..addRect(Offset.zero & size);
    final hole = this.hole;
    if (hole == null) {
      canvas.drawPath(screen, Paint()..color = EInkTheme.scrim);
      return;
    }
    final spot = RRect.fromRectAndRadius(hole, const Radius.circular(12));
    canvas.drawPath(
      Path.combine(PathOperation.difference, screen, Path()..addRRect(spot)),
      Paint()..color = EInkTheme.scrim,
    );
    // A solid outline keeps the spotlight visible on grayscale e-ink panels.
    canvas.drawRRect(
      spot,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = EInkTheme.background,
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) => old.hole != hole;
}

/// Diagram of the reader's tap zones: back | toggle bars | forward.
class TapZonesIllustration extends StatelessWidget {
  const TapZonesIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    final border = Border.all(color: Theme.of(context).colorScheme.outline);
    Widget zone(int flex, IconData icon) => Expanded(
          flex: flex,
          child: Container(
            height: 72,
            decoration: BoxDecoration(border: border),
            child: Icon(icon),
          ),
        );
    return Row(
      children: [
        zone(3, Icons.chevron_left),
        zone(4, Icons.fullscreen),
        zone(3, Icons.chevron_right),
      ],
    );
  }
}
