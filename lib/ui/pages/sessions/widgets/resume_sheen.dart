import 'package:flutter/material.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// While [active], a band of light sweeps across [child] every couple of
/// seconds — a nudge that a paused session is waiting on Resume. Shared by
/// Sessions's timer card and the fullscreen timer.
///
/// The sheen is clipped to a stadium, the shape of a default filled button,
/// and never takes taps. Still under the system's reduce-motion setting.
class ResumeSheen extends StatefulWidget {
  final bool active;
  final Widget child;

  const ResumeSheen({super.key, required this.active, required this.child});

  @override
  State<ResumeSheen> createState() => _ResumeSheenState();
}

class _ResumeSheenState extends State<ResumeSheen>
    with SingleTickerProviderStateMixin {
  /// One sweep and its rest.
  static const _cycle = Duration(milliseconds: 2400);

  /// The share of [_cycle] the sweep takes; the rest is still, so it's a
  /// glint, not a shimmer.
  static const _sweepShare = 0.4;

  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: _cycle,
  );

  bool get _animate =>
      widget.active && !reduceMotionOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant ResumeSheen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (_animate && !_sweep.isAnimating) {
      // Starts near the end of a rest (the value goes first, since setting
      // it stops a running controller), so the first sweep comes right
      // after pausing.
      _sweep
        ..value = 0.85
        ..repeat();
    } else if (!_animate && _sweep.isAnimating) {
      _sweep
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_animate) return widget.child;
    final radius = BorderRadius.circular(999);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _sweep,
        child: widget.child,
        builder: (context, child) {
          final t = (_sweep.value / _sweepShare).clamp(0.0, 1.0);
          final sweeping = t > 0 && t < 1;
          final x = -1.8 + 3.6 * Curves.easeInOut.transform(t);

          return Stack(
              children: [
                child!,
                if (sweeping)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ClipRRect(
                        borderRadius: radius,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(x - 0.8, -0.5),
                              end: Alignment(x + 0.8, 0.5),
                              colors: [
                                Colors.white.withValues(alpha: 0),
                                Colors.white.withValues(alpha: 0.45),
                                Colors.white.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
          );
        },
      ),
    );
  }
}
