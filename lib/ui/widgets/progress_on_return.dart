import 'package:flutter/material.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// Shows [value] — a progress fraction, or any number that only moves
/// forward with reading — easing from what was last on screen to its new
/// value when it changes.
///
/// The change is held back while another page sits on top of this one, and
/// played when this page is back in view. Sessions are saved on pages above
/// the ones showing progress (the session form, the post-session page), so
/// the new value arrives while it can't be seen; animating then would finish
/// unseen. The first value is shown as it is, so opening a page never
/// animates — only progress made since does.
class ProgressOnReturn extends StatefulWidget {
  final double value;
  final Widget Function(BuildContext context, double value) builder;
  final Duration duration;

  const ProgressOnReturn({
    super.key,
    required this.value,
    required this.builder,
    this.duration = const Duration(milliseconds: 1100),
  });

  @override
  State<ProgressOnReturn> createState() => _ProgressOnReturnState();
}

class _ProgressOnReturnState extends State<ProgressOnReturn> {
  /// The value the bar is heading to: [ProgressOnReturn.value] once this
  /// page is on top, the previous one until then.
  late double _target = widget.value;

  @override
  Widget build(BuildContext context) {
    // Rebuilds when the page comes back on top, as well as on new values.
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop) _target = widget.value;
    final instant = reduceMotionOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: _target),
      duration: instant ? Duration.zero : widget.duration,
      // Still for the first 30%, about as long as the page above takes to
      // slide away, so the fill starts once this page is fully in view.
      curve: const Interval(0.3, 1, curve: Curves.easeOutCubic),
      builder: (context, v, _) => widget.builder(context, v),
    );
  }
}
