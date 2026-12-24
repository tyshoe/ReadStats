import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// Lets a book's cover fly from where it was tapped into the book's page,
/// and back on the way out: the Library's rows, grid and Up next strip wrap
/// their covers in this, and the book page wraps its own.
///
/// The tag is the book's id, so a screen must never show one book's cover
/// twice through this — Flutter refuses two heroes with one tag on a page.
/// Without an [bookId] (or a cover) it's just [child], and with reduced
/// motion too: the cover is simply there when the page opens.
class BookCoverHero extends StatelessWidget {
  final int? bookId;
  final Widget child;

  const BookCoverHero({super.key, required this.bookId, required this.child});

  @override
  Widget build(BuildContext context) {
    final id = bookId;
    if (id == null || reduceMotionOf(context)) return child;
    return Hero(tag: 'book-cover-$id', child: child);
  }
}

/// How a screen reader hears a cover: as one picture called [label], or not
/// at all when there is none — whatever it is drawn from, blur, art or
/// stand-in. Every widget that draws a cover goes through this.
class CoverSemantics extends StatelessWidget {
  /// The book's title where nothing else names the book, null where the title
  /// is already in text (or in a label) beside it.
  final String? label;
  final Widget child;

  const CoverSemantics({super.key, required this.label, required this.child});

  @override
  Widget build(BuildContext context) => label == null
      ? ExcludeSemantics(child: child)
      : Semantics(
          image: true,
          label: label,
          excludeSemantics: true,
          child: child,
        );
}

/// A book's cover, drawn in the shape the user framed it in.
///
/// Covers are cropped to their shape on save, so drawing a square cover into a
/// 2:3 box would crop away the art the user deliberately kept. Every place a
/// cover appears goes through here so the two shapes can't drift apart.
class BookCover extends StatelessWidget {
  final String path;

  /// See [CoverSemantics.label]. Required, so every new cover makes the
  /// choice.
  final String? semanticLabel;

  /// See CoverShape.portrait / coverShapeSquare.
  final int? shape;

  /// The cover is laid out to this width; height follows from the shape.
  final double width;

  final double borderRadius;

  const BookCover({
    super.key,
    required this.path,
    required this.semanticLabel,
    required this.shape,
    required this.width,
    this.borderRadius = 6,
  });

  @override
  Widget build(BuildContext context) {
    return CoverSemantics(
      label: semanticLabel,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.file(
          File(path),
          width: width,
          height: width / CoverShape.aspectRatio(shape),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    );
  }
}

/// A cover filling a fixed box that may not match its shape — the library grid,
/// whose cells are all one size.
///
/// The art is drawn whole (never cropped) at the box's full width, centred, on
/// a blurred enlargement of itself. A portrait cover in a portrait box simply
/// fills it, so this costs nothing in the common case.
class BookCoverFill extends StatelessWidget {
  final String path;

  /// As [BookCover.semanticLabel]. It stands for [fallback] too, whose own
  /// text is never read.
  final String? semanticLabel;
  final int? shape;

  /// Drawn behind the blur, for the gap a square cover leaves in a tall box.
  final Widget? fallback;

  const BookCoverFill({
    super.key,
    required this.path,
    required this.semanticLabel,
    required this.shape,
    this.fallback,
  });

  @override
  Widget build(BuildContext context) =>
      CoverSemantics(label: semanticLabel, child: _art());

  Widget _art() {
    final file = File(path);
    final image = Image.file(
      file,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, _, _) => fallback ?? const SizedBox.shrink(),
    );

    if (shape != CoverShape.square) return image;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Backdrop: the same art blown up and blurred, so the filler always
        // matches the cover's own colours.
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Image.file(
            file,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            errorBuilder: (_, _, _) => fallback ?? const SizedBox.shrink(),
          ),
        ),
        Container(color: Colors.black.withValues(alpha: 0.15)),
        Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: Image.file(
              file,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
      ],
    );
  }
}
