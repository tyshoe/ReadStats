import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:read_stats/ui/pages/share/share_blur.dart';

/// What a card is drawn in: its background and the colors that read on it.
class ShareLook {
  /// `color`, `blur`, `dark` or `light`, or for a sticker `white`, `black` or
  /// `card`, which is stored as the reader's last choice.
  final String id;
  final String label;

  /// The background, or for a see-through sticker what it is made to sit on.
  final Color base;

  final Color ink;

  /// Bars, progress, small caps lines.
  final Color accent;

  /// For a chart's bars, where there is one to color: the cover's own color,
  /// lit until it stands out. [accent] when there is none to use.
  final Color highlight;

  /// The cover, blurred, to draw behind the card.
  final ShareBlur? blur;

  /// Nothing is drawn behind the card.
  final bool transparent;

  const ShareLook({
    required this.id,
    required this.label,
    required this.base,
    required this.ink,
    required this.accent,
    Color? highlight,
    this.blur,
    this.transparent = false,
  }) : highlight = highlight ?? accent;

  static const Color _white = Colors.white;
  static const Color _black = Color(0xFF14161A);
  static const List<Color> _stars = [
    Color(0xFFFBCB04),
    Color(0xFFDB9A00),
    Color(0xFFB27300),
    Color(0xFF9E6400),
  ];

  /// Quieter text. Still 4.5:1 on every background here.
  Color get muted => ink.withValues(alpha: transparent ? 0.9 : 0.84);

  /// Empty stars, unfilled bars, rules.
  Color get faint => ink.withValues(alpha: transparent ? 0.4 : 0.28);

  /// Behind a block of figures: away from the text's own shade, and dark or
  /// light enough to lift them off a busy background.
  Color get panel {
    final light = base.computeLuminance();
    if (!inkIsLight) {
      // Nor would white on one that is nearly white.
      return light > 0.7 && !transparent
          ? ink.withValues(alpha: 0.07)
          : Colors.white.withValues(alpha: 0.7);
    }
    // Black would vanish on a background that is nearly black already.
    if (blur == null && !transparent && light < 0.03) {
      return ink.withValues(alpha: 0.12);
    }
    return Colors.black.withValues(alpha: transparent ? 0.5 : 0.58);
  }

  bool get inkIsLight => ink.computeLuminance() > 0.5;

  /// The app's star yellow, or the lightest amber that stands out where the
  /// background is too close to it. [ink] where none does.
  Color get star => _stars.firstWhere(
    (color) => contrast(color, base) >= 3.5,
    orElse: () => ink,
  );

  /// Lifts see-through text off whatever photo it lands on.
  List<Shadow>? get textShadows => transparent
      ? [
          Shadow(
            color: (inkIsLight ? Colors.black : Colors.white).withValues(
              alpha: 0.45,
            ),
            blurRadius: 6,
          ),
        ]
      : null;

  /// The scheme for widgets that take their colors from the theme.
  ColorScheme get scheme =>
      ColorScheme.fromSeed(
        seedColor: accent,
        brightness: inkIsLight ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: accent,
        surface: base,
        onSurface: ink,
        onSurfaceVariant: muted,
        surfaceContainerHighest: Color.alphaBlend(
          ink.withValues(alpha: 0.14),
          base,
        ),
      );

  // ── The choices ───────────────────────────────────────────────────────────

  /// Backgrounds for a story or post, the one to open on first.
  static List<ShareLook> backdrops(List<Color> colors, {ShareBlur? blur}) {
    final hue = HSLColor.fromColor(colors.first);
    final tint = math.min(hue.saturation, 0.5);
    return [
      if (blur != null)
        ShareLook(
          id: 'blur',
          label: 'Blurred cover',
          base: Color.lerp(colors.first, Colors.black, 0.55)!,
          ink: _white,
          accent: _white,
          highlight: _lit(
            colors.first,
            Color.lerp(colors.first, Colors.black, 0.55)!,
          ),
          blur: blur,
        ),
      for (final (i, c) in colors.indexed) _colored(c, i),
      ShareLook(
        id: 'dark',
        label: 'Dark',
        base: HSLColor.fromAHSL(1, hue.hue, tint * 0.35, 0.075).toColor(),
        ink: _white,
        accent: hue.withSaturation(tint + 0.1).withLightness(0.7).toColor(),
      ),
      ShareLook(
        id: 'light',
        label: 'Light',
        base: HSLColor.fromAHSL(1, hue.hue, tint * 0.6, 0.955).toColor(),
        ink: _black,
        accent: hue.withSaturation(tint + 0.1).withLightness(0.24).toColor(),
      ),
    ];
  }

  /// Looks for a sticker: two see-through ones, and one on a solid card for a
  /// photo too busy to read over.
  static List<ShareLook> stickers(List<Color> colors) {
    final card = _colored(colors.first, 0);
    return [
      const ShareLook(
        id: 'white',
        label: 'White text',
        base: Color(0xFF3A3D42),
        ink: _white,
        accent: _white,
        transparent: true,
      ),
      const ShareLook(
        id: 'black',
        label: 'Black text',
        base: Color(0xFFE4E6EA),
        ink: _black,
        accent: _black,
        transparent: true,
      ),
      ShareLook(
        id: 'card',
        label: 'On a card',
        base: card.base,
        ink: card.ink,
        accent: card.accent,
        highlight: card.highlight,
      ),
    ];
  }

  /// [color] as a background, nudged until the text on it is easy to read.
  static ShareLook _colored(Color color, int index) {
    var hsl = HSLColor.fromColor(color);
    // Averaging a cover's pixels grays them; this gives the color back.
    final vivid = hsl.saturation < 0.08
        ? hsl.saturation
        : (hsl.saturation * 1.5).clamp(0.3, 0.78);
    hsl = hsl
        .withSaturation(vivid)
        .withLightness(hsl.lightness.clamp(0.16, 0.78));
    final light = contrast(_white, hsl.toColor()) >= 2.6;
    final ink = light ? _white : _black;
    for (var i = 0; i < 40; i++) {
      if (contrast(ink, hsl.toColor()) >= (light ? 7 : 8.5)) break;
      hsl = hsl.withLightness(
        (hsl.lightness + (light ? -0.015 : 0.015)).clamp(0.0, 1.0),
      );
    }
    return ShareLook(
      id: 'color',
      label: index == 0 ? 'Cover color' : 'Cover color ${index + 1}',
      base: hsl.toColor(),
      ink: ink,
      accent: ink,
      highlight: light ? _lit(color, hsl.toColor()) : null,
    );
  }

  /// [color] brightened until it stands out on the dark [base]. Null for a
  /// gray, which has no color to show.
  static Color? _lit(Color color, Color base) {
    var hsl = HSLColor.fromColor(color);
    if (hsl.saturation < 0.08) return null;
    hsl = hsl
        .withSaturation((hsl.saturation * 1.6).clamp(0.45, 0.85))
        .withLightness(math.max(hsl.lightness, 0.62));
    while (hsl.lightness < 0.86 && contrast(hsl.toColor(), base) < 4.5) {
      hsl = hsl.withLightness(hsl.lightness + 0.02);
    }
    return hsl.toColor();
  }

  static double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  // ── Colors from a cover ───────────────────────────────────────────────────

  /// The cover as RGBA at [width] across.
  static Future<Uint8List?> _pixelsOf(String path, int width) async {
    try {
      final codec = await ui.instantiateImageCodec(
        await File(path).readAsBytes(),
        targetWidth: width,
      );
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData();
      frame.image.dispose();
      codec.dispose();
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  /// The cover's one to three most telling colors, the strongest first: how
  /// much of the cover a hue takes, weighted toward vivid ones, with hues too
  /// alike counted as one. A gray cover gives one gray. Null when the file
  /// can't be read.
  static Future<List<Color>?> colorsOf(String path) async {
    final pixels = await _pixelsOf(path, 48);
    if (pixels == null) return null;

    const buckets = 24;
    final weight = List.filled(buckets, 0.0);
    final red = List.filled(buckets, 0.0);
    final green = List.filled(buckets, 0.0);
    final blue = List.filled(buckets, 0.0);
    var lightness = 0.0, count = 0;
    for (var i = 0; i + 3 < pixels.length; i += 4) {
      final r = pixels[i], g = pixels[i + 1], b = pixels[i + 2];
      final hsl = HSLColor.fromColor(Color.fromARGB(255, r, g, b));
      lightness += hsl.lightness;
      count++;
      // Near-black and near-white carry a hue no one would name.
      if (hsl.lightness < 0.08 || hsl.lightness > 0.94) continue;
      final chroma =
          (math.max(r, math.max(g, b)) - math.min(r, math.min(g, b))) / 255;
      if (chroma < 0.1) continue;
      final k = (hsl.hue / 360 * buckets).floor() % buckets;
      final w = chroma * math.sqrt(chroma);
      weight[k] += w;
      red[k] += r * w;
      green[k] += g * w;
      blue[k] += b * w;
    }
    if (count == 0) return null;

    final order = [for (var i = 0; i < buckets; i++) i]
      ..sort((a, b) => weight[b].compareTo(weight[a]));
    final total = weight.fold(0.0, (a, b) => a + b);
    final found = <Color>[];
    // Barely any color: a black and white photo with a red sticker still
    // counts, a warm gray scan doesn't.
    if (total / count > 0.004) {
      for (final k in order) {
        if (found.length == 3 || weight[k] < total * 0.07) break;
        final color = Color.fromARGB(
          255,
          (red[k] / weight[k]).round(),
          (green[k] / weight[k]).round(),
          (blue[k] / weight[k]).round(),
        );
        final hue = HSLColor.fromColor(color).hue;
        final fresh = found.every((c) {
          final d = (HSLColor.fromColor(c).hue - hue).abs();
          return math.min(d, 360 - d) >= 34;
        });
        if (fresh) found.add(color);
      }
    }
    if (found.isEmpty) {
      final l = (lightness / count).clamp(0.2, 0.75);
      found.add(HSLColor.fromAHSL(1, 220, 0.06, l).toColor());
    }
    return found;
  }
}
