import 'dart:math';

import 'package:flutter/material.dart';

/// While [active], soft rings spread out from behind [child], one after
/// another, to draw the eye to it. Made for a floating action button, whose
/// shape they keep. One still ring under the system's reduce-motion setting.
class PulseRings extends StatefulWidget {
  final bool active;
  final Color color;
  final Widget child;

  const PulseRings({
    super.key,
    required this.active,
    required this.color,
    required this.child,
  });

  @override
  State<PulseRings> createState() => _PulseRingsState();
}

class _PulseRingsState extends State<PulseRings>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spread = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant PulseRings oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final animate = widget.active && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_spread.isAnimating) {
      _spread.repeat();
    } else if (!animate) {
      // Where the first ring is part way out, for the still one.
      _spread.value = 0.2;
    }
  }

  @override
  void dispose() {
    _spread.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: widget.active ? _Rings(_spread, widget.color) : null,
    child: widget.child,
  );
}

class _Rings extends CustomPainter {
  final Animation<double> spread;
  final Color color;

  _Rings(this.spread, this.color) : super(repaint: spread);

  static const _reach = 20.0;

  /// A floating action button's corners.
  static const _corner = 16.0;

  @override
  void paint(Canvas canvas, Size size) {
    // Two rings, half a turn apart.
    for (final start in const [0.0, 0.5]) {
      final t = (spread.value - start) % 1.0;
      final out = _reach * Curves.easeOutCubic.transform(t);
      final alpha = 0.5 * pow(1 - t, 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).inflate(out),
          Radius.circular(_corner + out),
        ),
        Paint()..color = color.withValues(alpha: alpha.toDouble()),
      );
    }
  }

  @override
  bool shouldRepaint(_Rings oldDelegate) => oldDelegate.color != color;
}
