import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// What small text needs against its background (WCAG AA).
const smallTextContrast = 4.5;

/// What large text, icons and control outlines need (WCAG AA).
const iconContrast = 3.0;

/// How far apart two solid colors are, from 1 (the same) to 21 (black on
/// white).
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Black or white, whichever is easier to read on [background].
Color inkOn(Color background) =>
    contrastRatio(const Color(0xFFFFFFFF), background) >=
        contrastRatio(const Color(0xFF000000), background)
    ? const Color(0xFFFFFFFF)
    : const Color(0xFF000000);

/// The nearest shade of [color] that reaches [ratio] against every one of
/// [backgrounds]: the same hue, darker on light backgrounds and lighter on
/// dark ones. [color] itself where it already does.
Color readableShade(
  Color color,
  List<Color> backgrounds, {
  double ratio = smallTextContrast,
}) {
  bool reads(Color c) => backgrounds.every((b) => contrastRatio(c, b) >= ratio);
  if (reads(color)) return color;

  final lighten = inkOn(backgrounds.first).computeLuminance() > 0.5;
  final from = HSLColor.fromColor(color);
  var shade = color;
  for (var by = 0.01; by <= 1 && !reads(shade); by += 0.01) {
    final lightness = from.lightness + (lighten ? by : -by);
    shade = from.withLightness(lightness.clamp(0.0, 1.0)).toColor();
  }
  return shade;
}
