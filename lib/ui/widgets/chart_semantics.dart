import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// A chart as a screen reader meets it: one description (see
/// chart_descriptions.dart) instead of the drawing and its loose numbers.
///
/// Where tapping the drawing gives details, [steps] gives the same ones. A
/// finger landing on a bar is no use to someone who can't see it, so the
/// chart acts as a slider and a swipe up or down moves through them.
class ChartSemantics extends StatefulWidget {
  final String label;

  /// What each part of the chart says, oldest first. Starts on the last.
  final List<String> steps;

  /// The step picked by touch, so both ways in agree.
  final int? selected;

  /// Shows a step as if it had been tapped.
  final ValueChanged<int>? onStep;
  final Widget child;

  const ChartSemantics({
    super.key,
    required this.label,
    this.steps = const [],
    this.selected,
    this.onStep,
    required this.child,
  });

  @override
  State<ChartSemantics> createState() => _ChartSemanticsState();
}

class _ChartSemanticsState extends State<ChartSemantics> {
  late int? _index = widget.selected;

  @override
  void didUpdateWidget(ChartSemantics old) {
    super.didUpdateWidget(old);
    if (widget.selected != old.selected ||
        !listEquals(widget.steps, old.steps)) {
      _index = widget.selected;
    }
  }

  int _at(int by) {
    final last = widget.steps.length - 1;
    return math.max(0, math.min(last, (_index ?? last) + by));
  }

  void _move(int by) {
    final to = _at(by);
    setState(() => _index = to);
    widget.onStep?.call(to);
  }

  @override
  Widget build(BuildContext context) {
    final steps = widget.steps;
    final drawing = ExcludeSemantics(child: widget.child);
    if (steps.isEmpty) return Semantics(label: widget.label, child: drawing);
    return Semantics(
      container: true,
      slider: true,
      label: widget.label,
      value: steps[_at(0)],
      increasedValue: steps[_at(1)],
      decreasedValue: steps[_at(-1)],
      onIncrease: () => _move(1),
      onDecrease: () => _move(-1),
      child: drawing,
    );
  }
}
