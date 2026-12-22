import 'package:flutter/material.dart';
import 'package:read_stats/data/models/app_note.dart';
import 'package:read_stats/data/services/news_service.dart';

/// [picture]'s file for the theme: downloaded, or built into the app.
ImageProvider noteImage(BuildContext context, NotePicture picture) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final name = dark ? picture.srcDark ?? picture.src : picture.src;
  final file = NewsService.instance.pictureFile(name);
  return file != null
      ? FileImage(file)
      : AssetImage(NewsService.pictureAsset(name));
}

/// The backdrop screenshots stand on: the accent, deep enough in either theme
/// for a phone to stand out from it.
Color noteStageColor(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  return Color.alphaBlend(
    cs.primary.withValues(alpha: 0.25),
    cs.surfaceContainer,
  );
}

/// A note's picture at its own shape, with its numbered marks on it.
class NotePictureView extends StatelessWidget {
  final NotePicture picture;
  final bool showDots;

  const NotePictureView({
    super.key,
    required this.picture,
    this.showDots = true,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: picture.aspect,
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          children: [
            Positioned.fill(
              child: Image(
                image: noteImage(context, picture),
                fit: BoxFit.cover,
                semanticLabel: picture.alt,
                errorBuilder: (context, _, _) => ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                ),
              ),
            ),
            if (showDots)
              for (final (i, dot) in picture.dots.indexed)
                Positioned(
                  left: box.maxWidth * dot.x / 100 - NoteDotMark.size / 2,
                  top: box.maxHeight * dot.y / 100 - NoteDotMark.size / 2,
                  child: ExcludeSemantics(
                    child: NoteDotMark(number: i + 1, outlined: true),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// The number tying a mark on a picture to its line underneath.
class NoteDotMark extends StatelessWidget {
  static const size = 24.0;

  final int number;

  /// A ring in the accent, to stand clear of the picture behind it.
  final bool outlined;

  const NoteDotMark({super.key, required this.number, this.outlined = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.colorScheme.inverseSurface,
        shape: BoxShape.circle,
        border: outlined
            ? Border.all(color: theme.colorScheme.primary, width: 2)
            : null,
      ),
      child: Text(
        '$number',
        textScaler: TextScaler.noScaling,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onInverseSurface,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
    );
  }
}

/// A drawn phone around a screenshot, so a plain one is all a note needs.
class PhoneFrame extends StatelessWidget {
  final double width;
  final Widget child;

  const PhoneFrame({super.key, required this.width, required this.child});

  @override
  Widget build(BuildContext context) {
    final border = width / 44;
    final radius = width / 9.5;
    return Container(
      width: width,
      padding: EdgeInsets.all(border),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          strokeAlign: BorderSide.strokeAlignOutside,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - border),
        child: child,
      ),
    );
  }
}

/// A whole screen in a phone, or one part of a screen as a card, without its
/// numbers.
class FramedPicture extends StatelessWidget {
  final NotePicture picture;
  final double width;

  const FramedPicture({super.key, required this.picture, required this.width});

  @override
  Widget build(BuildContext context) {
    final view = NotePictureView(picture: picture, showDots: false);
    if (picture.isScreen) return PhoneFrame(width: width, child: view);
    final radius = BorderRadius.circular(12);
    return Container(
      width: width,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          strokeAlign: BorderSide.strokeAlignOutside,
        ),
      ),
      child: ClipRRect(borderRadius: radius, child: view),
    );
  }
}

/// The picture at the top of a note's sheet: a wide one across it, or up to
/// three screenshots fanned out like the covers on a recap's.
class NoteHeader extends StatelessWidget {
  final AppNote note;
  final double fanHeight;

  const NoteHeader({super.key, required this.note, this.fanHeight = 256});

  @override
  Widget build(BuildContext context) {
    final pictures = note.pictures;
    // One wide picture is a banner; a tall one is a screen, so it gets a phone.
    if (pictures.length == 1 && pictures.first.aspect > 1) {
      return NotePictureView(picture: pictures.first);
    }

    // Each phone hangs from [top] and runs past the bottom edge, so only its
    // upper part shows. The lowest layer is first.
    Widget phone(
      NotePicture picture, {
      required double width,
      required double top,
      double x = 0,
      double turn = 0,
    }) => Positioned(
      top: top,
      left: 0,
      right: 0,
      child: Center(
        child: Transform.translate(
          offset: Offset(x, 0),
          child: Transform.rotate(
            angle: turn,
            child: PhoneFrame(
              width: width,
              child: NotePictureView(picture: picture),
            ),
          ),
        ),
      ),
    );

    final side = fanHeight * 0.24;
    final pair = pictures.length == 2;
    return Container(
      height: fanHeight,
      width: double.infinity,
      color: noteStageColor(context),
      child: ClipRect(
        child: Stack(
          children: [
            // Two lean apart, so the pair stays centered.
            if (pair)
              phone(pictures[1], width: 130, top: side, x: 60, turn: 0.1)
            else if (pictures.length > 1)
              phone(pictures[1], width: 122, top: side, x: -88, turn: -0.16),
            if (pictures.length > 2)
              phone(pictures[2], width: 122, top: side, x: 88, turn: 0.16),
            phone(
              pictures.first,
              width: 142,
              top: fanHeight * 0.13,
              x: pair ? -52 : 0,
              turn: pair ? -0.06 : 0,
            ),
          ],
        ),
      ),
    );
  }
}
