import 'package:flutter/material.dart';
import 'package:read_stats/data/utils/contrast.dart';

/// Colors for small text, which needs more contrast than the fills, icons and
/// charts that show the reader's accent exactly as picked.
extension ReadableColors on ColorScheme {
  /// Shades already worked out, by the color asked for. Kept with the scheme,
  /// since text asks on every build.
  static final _shades = Expando<Map<Color, Color>>();
  static final _muted = Expando<Color>();

  /// The accent where it is small text: a shade of it that can be read.
  Color get accentText => readable(primary);

  /// The accent behind a small label, dark or light enough for [onPrimary].
  /// Icons are large enough for the accent itself.
  Color get accentFill =>
      (_shades[this] ??= {})[onPrimary] ??= readableShade(primary, [onPrimary]);

  /// Quiet text: captions, units and axis labels, a step below
  /// [onSurfaceVariant]. Not for anything switched off, which may be fainter.
  Color get mutedText => _muted[this] ??= _quietest();

  /// The shade of [color] that small text can use on any of the app's pages,
  /// cards and sheets, and on a light tint of the accent.
  Color readable(Color color) =>
      (_shades[this] ??= {})[color] ??= readableShade(color, [
        surfaceContainerHighest,
        Color.alphaBlend(primary.withValues(alpha: 0.2), surfaceContainerLow),
      ]);

  Color _quietest() {
    for (var t = 0.55; t < 1; t += 0.02) {
      final color = Color.lerp(surface, onSurface, t)!;
      if (contrastRatio(color, surfaceContainerHighest) >= smallTextContrast) {
        return color;
      }
    }
    return onSurface;
  }
}
