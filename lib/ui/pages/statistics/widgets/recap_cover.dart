import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';

/// A book's cover as the recap draws it: in the book's own shape, with its
/// initial on a tint when there is no art, so a coverless book still holds
/// its place in a fan, on the shelf or in a slice of the time bar.
///
/// Never read out: wherever one stands, the recap also names the book in text.
class RecapCover extends StatelessWidget {
  final RecapBook book;
  final double width;
  final double radius;

  /// Lifts the cover off the page — for covers that stand alone or overlap.
  final bool shadow;

  const RecapCover({
    super.key,
    required this.book,
    required this.width,
    this.radius = 6,
    this.shadow = false,
  });

  double get height => width / CoverShape.aspectRatio(book.coverShape);

  @override
  Widget build(BuildContext context) {
    final path = book.coverPath;
    final placeholder = RecapCoverPlaceholder(book: book);
    final art = SizedBox(
      width: width,
      height: height,
      child: path == null || path.isEmpty
          ? placeholder
          : Image.file(
              File(path),
              excludeFromSemantics: true,
              fit: BoxFit.cover,
              cacheWidth: (width * MediaQuery.devicePixelRatioOf(context))
                  .round(),
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
    final clipped = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: art,
    );
    if (!shadow) return CoverSemantics(label: null, child: clipped);
    return CoverSemantics(
      label: null,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: clipped,
      ),
    );
  }
}

/// The stand-in for a book with no cover: its initial on the accent's tint.
class RecapCoverPlaceholder extends StatelessWidget {
  final RecapBook book;

  const RecapCoverPlaceholder({super.key, required this.book});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ColoredBox(
      color: Color.alphaBlend(
        cs.primary.withValues(alpha: 0.18),
        cs.surfaceContainerHighest,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Center(
          child: Text(
            book.title.isEmpty ? '?' : book.title.substring(0, 1).toUpperCase(),
            style: TextStyle(
              fontSize: (constraints.maxWidth * 0.4).clamp(8, 40),
              fontWeight: FontWeight.w800,
              color: cs.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// A cover blurred to a wash of its colours, fading into the page. Without a
/// cover, the accent's container colour does the same job.
class RecapBackdrop extends StatelessWidget {
  final String? path;

  /// Laid over the blur to keep text on it legible; down into the page unless
  /// given.
  final Gradient? fade;

  /// How the blur treats the edges: they darken unless given. Something as
  /// small as a button needs [TileMode.clamp], or it is all edge.
  final TileMode edges;

  const RecapBackdrop({
    super.key,
    required this.path,
    this.fade,
    this.edges = TileMode.decal,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final page = theme.scaffoldBackgroundColor;
    final path = this.path;
    final fallback = ColoredBox(color: theme.colorScheme.primaryContainer);

    return Stack(
      fit: StackFit.expand,
      children: [
        // Stops short of the bottom, under where the default fade has gone
        // solid. Sharing its edge, the blur showed through as a thin line
        // whenever that edge fell between pixels, as when the page stretches.
        Padding(
          padding: EdgeInsets.only(bottom: fade == null ? 8 : 0),
          child: ClipRect(
            child: path == null || path.isEmpty
                ? fallback
                : ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: 36,
                      sigmaY: 36,
                      tileMode: edges,
                    ),
                    child: Image.file(
                      File(path),
                      excludeFromSemantics: true,
                      fit: BoxFit.cover,
                      // Blurred this far, a thumbnail looks the same as the
                      // full cover and costs nothing to decode.
                      cacheWidth: 64,
                      errorBuilder: (_, _, _) => fallback,
                    ),
                  ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient:
                fade ??
                LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    page.withValues(alpha: 0.35),
                    page.withValues(alpha: 0.62),
                    page,
                  ],
                  stops: const [0, 0.5, 0.92],
                ),
          ),
        ),
      ],
    );
  }
}

/// Up to five covers fanned like a hand of cards: the first upright in the
/// middle, the rest tilting away to either side behind it.
class RecapCoverFan extends StatelessWidget {
  final List<RecapBook> books;

  const RecapCoverFan({super.key, required this.books});

  static const double _baseWidth = 104;

  /// Per slot, in paint order from the back: (sideways shift in cover widths,
  /// tilt in radians, scale, index into [books]).
  static List<(double, double, double, int)> _slots(int count) =>
      switch (count) {
        1 => [(0, 0, 1, 0)],
        2 => [(-0.32, -0.09, 0.92, 1), (0.32, 0.09, 0.92, 0)],
        3 => [(-0.62, -0.15, 0.84, 1), (0.62, 0.15, 0.84, 2), (0, 0, 1, 0)],
        4 => [
          (-1.02, -0.24, 0.74, 3),
          (1.02, 0.24, 0.74, 2),
          (-0.36, -0.08, 0.9, 1),
          (0.36, 0.08, 0.9, 0),
        ],
        _ => [
          (-1.12, -0.26, 0.72, 3),
          (1.12, 0.26, 0.72, 4),
          (-0.62, -0.14, 0.84, 1),
          (0.62, 0.14, 0.84, 2),
          (0, 0, 1, 0),
        ],
      };

  @override
  Widget build(BuildContext context) {
    final count = books.length.clamp(1, 5);
    return Stack(
      alignment: Alignment.bottomCenter,
      clipBehavior: Clip.none,
      children: [
        for (final (shift, tilt, scale, index) in _slots(count))
          Transform.translate(
            offset: Offset(shift * _baseWidth, 0),
            child: Transform.rotate(
              angle: tilt,
              alignment: Alignment.bottomCenter,
              child: RecapCover(
                book: books[index],
                width: _baseWidth * scale,
                radius: 8,
                shadow: true,
              ),
            ),
          ),
      ],
    );
  }
}
