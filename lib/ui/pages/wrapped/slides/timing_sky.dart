import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The when-you-read slide's backdrop: the sky at the reader's time of day,
/// drawn flat — a sky graded top to bottom, the sun or moon, and rolling
/// hills along the foot. Stands in for the usual drifting backdrop on that
/// slide.
///
/// The light comes from where the sun or moon actually is: at sunrise and
/// sunset it is low on the horizon and the sky glows from below; in the
/// afternoon and at night it is high, and the light falls from above.
/// Sunrise is on the right and sunset on the left, east and west.
class TimingSky extends StatelessWidget {
  /// Index into kDaypartLabels: morning, afternoon, evening, night.
  final int daypart;

  /// Where the player's top bar ends: the sky's high lights stay below it.
  final double top;

  /// How far above the foot the hills begin. Null is a little over an eighth
  /// of the height. A share image has them higher, with the ReadStats mark on
  /// them; they roll no taller for it.
  final double? ground;

  /// The slide's entrance: the sun rises, sets or appears with it.
  final Animation<double> entrance;

  /// Loops behind the slide: stars twinkle and the glow breathes.
  final Animation<double> ambient;

  const TimingSky({
    super.key,
    required this.daypart,
    required this.top,
    this.ground,
    required this.entrance,
    required this.ambient,
  });

  /// For type on the sky near the horizon, where it is lightest: the front
  /// hills' own color, darker, or white at night.
  static Color inkFor(int daypart) {
    final scene = _scenes[daypart.clamp(0, 3)];
    return scene.body == _Body.moon
        ? Colors.white
        : Color.lerp(scene.hills.last, Colors.black, 0.35)!;
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _TimingSkyPainter(
          scene: _scenes[daypart.clamp(0, 3)],
          top: top,
          ground: ground,
          entrance: entrance,
          ambient: ambient,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

enum _Body { lowSun, highSun, moon }

class _Scene {
  /// The sky, top to horizon.
  final List<Color> sky;
  final _Body body;
  final Color bodyColor;

  /// The light the sun or moon throws across the sky.
  final Color glow;

  /// Horizontal position of the sun or moon, as a fraction of the width.
  final double x;

  /// Hills, back to front.
  final List<Color> hills;
  final int stars;

  const _Scene({
    required this.sky,
    required this.body,
    required this.bodyColor,
    required this.glow,
    required this.x,
    required this.hills,
    this.stars = 0,
  });
}

const _scenes = [
  // Sunrise: indigo night lifting to peach, the sun low in the east.
  _Scene(
    sky: [
      Color(0xFF2E2F7A),
      Color(0xFF7D6BB8),
      Color(0xFFF2A68A),
      Color(0xFFFFD39A),
    ],
    body: _Body.lowSun,
    bodyColor: Color(0xFFFFF1C9),
    glow: Color(0xFFFFE0A3),
    x: 0.76,
    hills: [Color(0xFF5E7FA8), Color(0xFF2F5F7E), Color(0xFF1B3F57)],
  ),
  // Afternoon: open blue sky, the sun high.
  _Scene(
    sky: [
      Color(0xFF0B5CAD),
      Color(0xFF2A93DA),
      Color(0xFF6CC4EC),
      Color(0xFFB8E6F5),
    ],
    body: _Body.highSun,
    bodyColor: Color(0xFFFFF6C2),
    glow: Color(0xFFFFFBE0),
    x: 0.76,
    hills: [Color(0xFF7CC26A), Color(0xFF4A9C4E), Color(0xFF2E7339)],
  ),
  // Sunset: violet overhead burning down to orange, the sun low in the west.
  _Scene(
    sky: [
      Color(0xFF3A1C71),
      Color(0xFFB0306E),
      Color(0xFFF2694A),
      Color(0xFFFFB25C),
    ],
    body: _Body.lowSun,
    bodyColor: Color(0xFFFFE3A0),
    glow: Color(0xFFFFC46B),
    x: 0.24,
    hills: [Color(0xFFA8405A), Color(0xFF762845), Color(0xFF4E1733)],
  ),
  // Night: deep navy, the moon high among the stars.
  _Scene(
    sky: [
      Color(0xFF040823),
      Color(0xFF0D1650),
      Color(0xFF1C2A7A),
      Color(0xFF2B3C96),
    ],
    body: _Body.moon,
    bodyColor: Color(0xFFF2F4FF),
    glow: Color(0xFFB8C6FF),
    x: 0.78,
    hills: [Color(0xFF1E2B78), Color(0xFF141E5A), Color(0xFF0B1240)],
    stars: 30,
  ),
];

class _TimingSkyPainter extends CustomPainter {
  final _Scene scene;
  final double top;
  final double? ground;
  final Animation<double> entrance;
  final Animation<double> ambient;

  _TimingSkyPainter({
    required this.scene,
    required this.top,
    required this.ground,
    required this.entrance,
    required this.ambient,
  }) : super(repaint: Listenable.merge([entrance, ambient]));

  /// How far above the foot the hills begin, as a fraction of the height.
  static const _ground = 0.13;

  /// How tall the hills roll in a share image.
  static const _shareSwell = 54.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final t = ambient.value * 2 * math.pi;
    final arrive = Curves.easeOutCubic.transform(
      const Interval(0, 0.7).transform(entrance.value),
    );
    final ground = this.ground ?? h * _ground;
    // A share image is shorter, so what hangs in the sky is smaller and
    // keeps to the corner beside the headline.
    final share = this.ground != null;
    final swell = share ? _shareSwell : ground;
    final horizon = h - ground;
    final atHorizon = horizon / h;

    // The sky, graded down to the horizon.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: scene.sky,
          stops: [0, atHorizon * 0.46, atHorizon * 0.83, atHorizon],
        ).createShader(rect),
    );

    // Where the sun or moon sits. Low suns sit on the horizon, half behind
    // the hills — sunrise climbs into place, sunset sinks into it. High ones
    // hang under the top bar.
    final low = scene.body == _Body.lowSun;
    final r = switch (scene.body) {
      _Body.lowSun => share ? 32.0 : 38.0,
      _Body.highSun => share ? 22.0 : 30.0,
      _Body.moon => share ? 21.0 : 26.0,
    };
    final hills = _ranges(size, horizon, swell);
    final travel = scene.x > 0.5 ? 1.0 : -1.0; // up at sunrise, down at sunset
    // A low sun sits on the far hills, half risen, like a sunrise icon.
    final y = low
        ? _surface(hills.$1, w * scene.x, h) +
              r * 0.1 +
              (1 - arrive) * 60 * travel
        : top + (share ? 44 : 70) + (1 - arrive) * 24;
    final x = share && !low ? 0.83 : scene.x;
    final center = Offset(w * x, y + 3 * math.sin(t));

    // The light, thrown from the body itself, breathing slowly.
    final breathe = 0.9 + 0.1 * math.sin(t * 2);
    final glowRadius = (low ? w * 1.05 : w * 0.75) * breathe;
    canvas.drawCircle(
      center,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            scene.glow.withValues(alpha: (low ? 0.55 : 0.4) * arrive),
            scene.glow.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: glowRadius)),
    );
    if (low) {
      // The band of light along the horizon at sunrise and sunset.
      final band = Rect.fromLTRB(0, horizon - h * 0.28, w, horizon);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              scene.glow.withValues(alpha: 0.35 * arrive),
              scene.glow.withValues(alpha: 0),
            ],
          ).createShader(band),
      );
    }

    // Stars, kept to the strip under the top bar and the right-hand edge
    // beside the headline, so none lands on the type.
    final random = math.Random(7);
    for (var i = 0; i < scene.stars; i++) {
      final at = i.isEven
          ? Offset(
              w *
                  (share
                      ? 0.6 + random.nextDouble() * 0.4
                      : random.nextDouble()),
              top + 6 + random.nextDouble() * 56,
            )
          : Offset(
              w * (0.74 + random.nextDouble() * 0.24),
              top +
                  (share ? -10 : 62) +
                  random.nextDouble() * (share ? 85 : 110),
            );
      final radius = 0.6 + random.nextDouble() * 1.2;
      final phase = random.nextDouble() * 2 * math.pi;
      final twinkle = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(t * 3 + phase));
      canvas.drawCircle(
        at,
        radius,
        Paint()..color = Colors.white.withValues(alpha: 0.8 * twinkle * arrive),
      );
    }

    _paintBody(canvas, center, r, arrive, t);
    _paintHills(canvas, size, hills);
  }

  void _paintBody(
    Canvas canvas,
    Offset center,
    double r,
    double arrive,
    double t,
  ) {
    final opacity = scene.body == _Body.lowSun ? 1.0 : arrive;
    if (opacity <= 0) return;
    final fill = Paint()..color = scene.bodyColor.withValues(alpha: opacity);

    switch (scene.body) {
      case _Body.moon:
        // A crescent: the disc with a bite taken from its upper right.
        canvas.drawPath(
          Path.combine(
            PathOperation.difference,
            Path()..addOval(Rect.fromCircle(center: center, radius: r)),
            Path()..addOval(
              Rect.fromCircle(
                center: center + Offset(r * 0.45, -r * 0.3),
                radius: r * 0.9,
              ),
            ),
          ),
          fill,
        );
      case _Body.highSun:
        // Rays, turning slowly.
        final ray = Paint()
          ..color = scene.bodyColor.withValues(alpha: 0.6 * opacity)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 12; i++) {
          final angle = i * math.pi / 6 + t / 6;
          final dir = Offset(math.cos(angle), math.sin(angle));
          canvas.drawLine(
            center + dir * (r * 1.27),
            center + dir * (r * 1.6),
            ray,
          );
        }
        canvas.drawCircle(center, r, fill);
      case _Body.lowSun:
        canvas.drawCircle(center, r, fill);
    }
  }

  /// Three rolling ranges — back, middle and front — each a run of soft
  /// crests. The far range dips where the low suns sit, east and west, so
  /// they show above it. [ground] is how tall they roll.
  static (Path, Path, Path) _ranges(Size size, double horizon, double ground) {
    final w = size.width;
    final h = size.height;

    Path range(double base, List<(double, double)> crests) {
      // crests: (x fraction, height above base as a fraction of the ground).
      final path = Path()..moveTo(0, h);
      path.lineTo(0, base - crests.first.$2 * ground);
      for (var i = 1; i < crests.length; i++) {
        final (x0, y0) = crests[i - 1];
        final (x1, y1) = crests[i];
        final p0 = Offset(w * x0, base - y0 * ground);
        final p1 = Offset(w * x1, base - y1 * ground);
        final mid = (p0 + p1) / 2;
        path.quadraticBezierTo(p0.dx, p0.dy, mid.dx, mid.dy);
        if (i == crests.length - 1) path.lineTo(p1.dx, p1.dy);
      }
      path
        ..lineTo(w, h)
        ..close();
      return path;
    }

    return (
      range(horizon + ground * 0.05, const [
        (-0.1, 0.30),
        (0.08, 0.50),
        (0.26, 0.18),
        (0.50, 0.58),
        (0.74, 0.18),
        (0.94, 0.50),
        (1.1, 0.35),
      ]),
      range(horizon + ground * 0.35, const [
        (-0.1, 0.20),
        (0.15, 0.42),
        (0.45, 0.12),
        (0.72, 0.38),
        (1.1, 0.10),
      ]),
      range(horizon + ground * 0.68, const [
        (-0.1, 0.10),
        (0.25, 0.32),
        (0.55, 0.08),
        (0.85, 0.26),
        (1.1, 0.12),
      ]),
    );
  }

  /// The ranges back to front, with a few round trees on the middle one.
  void _paintHills(Canvas canvas, Size size, (Path, Path, Path) ranges) {
    final w = size.width;
    final h = size.height;
    final (back, middle, front) = ranges;

    canvas.drawPath(back, Paint()..color = scene.hills[0]);
    canvas.drawPath(middle, Paint()..color = scene.hills[1]);

    // Round trees standing on the middle range, in its own colour but a
    // shade darker, as in a flat landscape print.
    final tree = Paint()
      ..color = Color.lerp(scene.hills[1], Colors.black, 0.18)!;
    for (final (x, s) in const [(0.10, 1.0), (0.16, 0.7), (0.80, 0.85)]) {
      final baseY = _surface(middle, w * x, h);
      final canopy = 10.0 * s;
      canvas.drawRect(
        Rect.fromLTWH(w * x - 1.5, baseY - canopy * 2.2, 3, canopy * 2.2),
        tree,
      );
      canvas.drawCircle(Offset(w * x, baseY - canopy * 2.4), canopy, tree);
    }

    canvas.drawPath(front, Paint()..color = scene.hills[2]);
  }

  /// The top of [path] at [x]: found by stepping down until inside.
  static double _surface(Path path, double x, double h) {
    for (var y = 0.0; y < h; y += 2) {
      if (path.contains(Offset(x, y))) return y + 2;
    }
    return h;
  }

  @override
  bool shouldRepaint(covariant _TimingSkyPainter old) =>
      old.scene != scene ||
      old.top != top ||
      old.ground != ground ||
      old.entrance != entrance ||
      old.ambient != ambient;
}
