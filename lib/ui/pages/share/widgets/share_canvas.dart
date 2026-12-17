import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:read_stats/ui/pages/share/share_look.dart';
import 'package:read_stats/ui/pages/share/share_models.dart';
import 'package:read_stats/ui/pages/share/widgets/share_parts.dart';

/// A finished share image, laid out at its real size whatever phone it is on:
/// the background, the card inside the part of the frame no app draws over,
/// and the ReadStats mark.
///
/// The preview is this same widget scaled down, so what is sent can't differ
/// from what was shown. Text size and bold text settings stop here — the
/// picture is for other people's screens.
class ShareCanvas extends StatelessWidget {
  final ShareCard card;
  final ShareFormat format;
  final ShareLook look;
  final Set<ShareDetail> hidden;

  /// From `ShareFont`. The theme's font without one.
  final String? fontFamily;

  const ShareCanvas({
    super.key,
    required this.card,
    required this.format,
    required this.look,
    required this.hidden,
    this.fontFamily,
  });

  static const double _brandGap = 16;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final font = theme.textTheme.bodyMedium ?? const TextStyle();
    final style = font.copyWith(
      fontFamily: fontFamily,
      color: look.ink,
      decoration: TextDecoration.none,
      shadows: look.textShadows,
      height: 1.25,
    );
    // The solid sticker keeps its text off its own edge.
    final plate = format.isSticker && !look.transparent;
    final inset = plate ? const EdgeInsets.all(22) : format.padding;
    final box = Size(
      format.size.width - inset.horizontal,
      format.size.height - inset.vertical - _brandGap - ShareBrand.height,
    );
    final env = ShareEnv(format: format, look: look, hidden: hidden, box: box);

    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        size: format.size,
        padding: EdgeInsets.zero,
        viewPadding: EdgeInsets.zero,
        viewInsets: EdgeInsets.zero,
        textScaler: TextScaler.noScaling,
        boldText: false,
        disableAnimations: true,
        // Covers decode to the size they are drawn at: for the image, not for
        // this phone's screen. One over the capture's 3×, for covers a card
        // enlarges.
        devicePixelRatio: 4,
      ),
      child: Theme(
        data: card.ownFrame
            ? theme
            : ThemeData(
                colorScheme: look.scheme,
                textTheme: theme.textTheme.apply(
                  fontFamily: fontFamily,
                  bodyColor: look.ink,
                  displayColor: look.ink,
                ),
              ),
        child: DefaultTextStyle(
          style: style,
          child: IconTheme(
            data: IconThemeData(color: look.ink, size: 18),
            child: Builder(
              builder: (context) => _body(context, env, inset, plate),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    ShareEnv env,
    EdgeInsets inset,
    bool plate,
  ) {
    if (card.ownFrame) {
      return SizedBox.fromSize(
        size: format.size,
        child: card.builder(context, env),
      );
    }

    // Shrinks rather than overflows, however long the title.
    final content = FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(width: env.box.width, child: card.builder(context, env)),
    );
    final brand = SizedBox(
      height: ShareBrand.height,
      child: ShareBrand(look: look),
    );

    if (format.isSticker) {
      return Container(
        width: format.size.width,
        padding: inset,
        decoration: plate
            ? BoxDecoration(
                gradient: shareGradient(look.base),
                borderRadius: BorderRadius.circular(28),
              )
            : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: env.box.height),
              child: content,
            ),
            const SizedBox(height: _brandGap),
            brand,
          ],
        ),
      );
    }

    return SizedBox.fromSize(
      size: format.size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ShareBackdrop(look: look),
          Padding(
            padding: inset,
            child: Column(
              children: [
                Expanded(child: Center(child: content)),
                const SizedBox(height: _brandGap),
                brand,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// [base] lit a little from above, so a plain color isn't a flat one.
Gradient shareGradient(Color base) {
  final hsl = HSLColor.fromColor(base);
  Color shift(double by) =>
      hsl.withLightness((hsl.lightness + by).clamp(0.0, 1.0)).toColor();
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [shift(0.025), base, shift(-0.05)],
    stops: const [0, 0.45, 1],
  );
}

/// What fills the frame behind a card.
class ShareBackdrop extends StatelessWidget {
  final ShareLook look;

  const ShareBackdrop({super.key, required this.look});

  @override
  Widget build(BuildContext context) {
    final blur = look.blur;
    if (blur == null) {
      return DecoratedBox(
        decoration: BoxDecoration(gradient: shareGradient(look.base)),
      );
    }
    // Down to where quiet text still reads on the brightest part of it: a
    // pale cover needs more than a dark one.
    final shade = (1 - 0.4 / math.max(blur.peak, 0.01)).clamp(0.3, 0.62);
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Enlarged past the frame, to the middle of the cover.
          Transform.scale(
            scale: 1.25,
            child: RawImage(
              image: blur.image,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: shade),
                  Colors.black.withValues(alpha: shade + 0.16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
