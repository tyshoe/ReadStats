import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:read_stats/domain/year_wrapped.dart';
import 'package:read_stats/ui/pages/book/widgets/rating_favorite_row.dart';
import 'package:read_stats/ui/pages/wrapped/slides/wrapped_slide_view.dart';
import 'package:read_stats/ui/pages/wrapped/wrapped_style.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';

/// The year's rated books in sections by stars, 5 down to 1, as readers
/// post them: no order within a section, a half rating marked "½" on the
/// cover. Books set aside aren't here, as nowhere in Wrapped.
///
/// One slide, never scrolled or split: covers shrink to fit, from six a row
/// to ten, and past that each section shows what fits and ends on "+N".
///
/// Above them, a verdict on the year in a line and the average beside its
/// stars; the covers carry the rest. Favourites carry a heart on the cover.
class ByRatingSlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;

  const ByRatingSlide({super.key, required this.env, required this.palette});

  static const _gap = 6.0;
  static const _heading = 18.0;
  static const _headingGap = 6.0;
  static const _sectionGap = 12.0;

  @override
  Widget build(BuildContext context) {
    final w = env.w;
    final a = env.entrance;
    final sections = w.ratingSections;
    final average = w.averageRating;
    // The year summed up by how it was rated, not counted: the sections
    // below already say how many there were.
    final verdict = average >= 4.5
        ? 'You loved\nnearly all of it.'
        : average >= 4
        ? 'A year of books\nyou loved.'
        : average >= 3.5
        ? 'More hits\nthan misses.'
        : average >= 3
        ? 'A mixed bag\nof a year.'
        : 'A tough critic\nthis year.';

    final stars = CurvedAnimation(
      parent: a,
      curve: const Interval(0.12, 0.7, curve: Curves.easeOutExpo),
    );

    return SlideBody(
      children: [
        SlideEyebrow('By rating', entrance: a),
        const SizedBox(height: 14),
        Reveal(
          animation: a,
          start: 0.02,
          end: 0.4,
          child: Text(verdict, style: WrappedType.headline(context, size: 30)),
        ),
        const SizedBox(height: 16),
        Reveal(
          animation: a,
          start: 0.08,
          end: 0.45,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Ticks up in tenths, as the other slides' figures count.
              CountUp(
                animation: a,
                value: (average * 10).round(),
                format: (tenths) => (tenths / 10).toStringAsFixed(1),
                start: 0.12,
                end: 0.7,
                style: WrappedType.hero(
                  context,
                  size: 64,
                  color: palette.accent,
                ),
              ),
              const SizedBox(width: 14),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The stars fill alongside the figure.
                    AnimatedBuilder(
                      animation: stars,
                      builder: (context, _) => WrappedStars(
                        rating: average * stars.value,
                        size: 18,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'average across '
                      '${YearWrapped.plural(w.ratedBooks.length, 'book')}',
                      style: WrappedType.caption(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // A fixed gap, not a SlideGap: two flexes would split the room, and
        // the covers need all of it.
        const SizedBox(height: 20),
        Flexible(
          child: LayoutBuilder(
            builder: (context, box) => _sections(
              context,
              sections,
              box.maxWidth,
              box.maxHeight,
            ),
          ),
        ),
      ],
    );
  }

  /// The fewest columns, from six to ten, that fit every cover; at ten, as
  /// many rows a section as fit.
  Widget _sections(
    BuildContext context,
    List<({int stars, List<WrappedBook> books})> sections,
    double width,
    double height,
  ) {
    // A hair under the exact share, so rounding never wraps the last cover
    // of a full row onto a line of its own.
    double coverWidth(int c) => (width - _gap * (c - 1)) / c - 0.01;
    double heightFor(int c, int maxRows) {
      final h = coverWidth(c) * 1.5;
      var total = sections.length * (_heading + _headingGap) +
          (sections.length - 1) * _sectionGap;
      for (final s in sections) {
        final rows = math.min((s.books.length + c - 1) ~/ c, maxRows);
        total += rows * h + (rows - 1) * _gap;
      }
      return total;
    }

    const most = 1 << 20;
    var columns = 10;
    var maxRows = most;
    for (var c = 6; c <= 10; c++) {
      if (heightFor(c, most) <= height) {
        columns = c;
        break;
      }
    }
    if (heightFor(columns, most) > height) {
      maxRows = 1;
      while (heightFor(columns, maxRows + 1) <= height) {
        maxRows++;
      }
    }
    final cw = coverWidth(columns);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, s) in sections.indexed) ...[
          if (i > 0) const SizedBox(height: _sectionGap),
          Reveal(
            animation: env.entrance,
            start: 0.15 + i * 0.08,
            end: 0.55 + i * 0.08,
            lift: 16,
            child: _section(context, s, cw, columns * maxRows),
          ),
        ],
      ],
    );
  }

  Widget _section(
    BuildContext context,
    ({int stars, List<WrappedBook> books}) s,
    double w,
    int room,
  ) {
    final over = s.books.length > room;
    final shown = over ? s.books.take(room - 1).toList() : s.books;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: _heading,
          child: Row(
            children: [
              for (var k = 0; k < s.stars; k++)
                const Icon(
                  Icons.star_rounded,
                  size: _heading,
                  color: WrappedStars.starColor,
                ),
              const SizedBox(width: 6),
              // The stars before it are only drawn.
              Text(
                '${s.books.length}',
                semanticsLabel:
                    '${RatingFavoriteRow.describe(s.stars.toDouble())}, '
                    '${s.books.length} '
                    '${s.books.length == 1 ? 'book' : 'books'}',
                style: WrappedType.caption(context, alpha: 0.8)
                    .copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const SizedBox(height: _headingGap),
        Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [
            for (final b in shown) _cover(context, b, w),
            if (over) _more(context, s.books.length - shown.length, w),
          ],
        ),
      ],
    );
  }

  /// Every cover the same book shape — square audiobook art whole on a blur
  /// of itself — with "½" in the corner for a half rating. A screen reader
  /// hears the title and the marks together, in words.
  Widget _cover(BuildContext context, WrappedBook book, double w) {
    final radius = w * 0.08;
    final art = book.hasCover
        ? ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: BookCoverFill(
              path: book.coverPath!,
              semanticLabel: null,
              shape: book.coverShape,
            ),
          )
        : WrappedCover(
            book: book,
            semanticLabel: null,
            width: w,
            palette: palette,
          );
    return SizedBox(
      width: w,
      height: w * 1.5,
      child: CoverSemantics(
        label: [
          book.title,
          RatingFavoriteRow.describe(book.rating),
          if (book.isFavorite) 'favorite',
          if (book.timesFinished > 1) 'finished ${book.timesFinished} times',
        ].join(', '),
        child: Stack(
        fit: StackFit.expand,
        children: [
          art,
          if (book.isFavorite)
            Positioned(
              left: 2,
              top: 2,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.favorite,
                  size: math.max(9, w * 0.18),
                  color: const Color(0xFFFF6B8B),
                ),
              ),
            ),
          // A drawn cover marks it itself.
          if (book.hasCover && book.timesFinished > 1)
            Positioned(
              right: 2,
              top: 2,
              child: WrappedTimesBadge(book: book, width: w),
            ),
          if (book.rating % 1 != 0)
            Positioned(
              right: 2,
              bottom: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  '½',
                  style: TextStyle(
                    color: WrappedStars.starColor,
                    fontSize: math.max(8, w * 0.2),
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
              ),
            ),
        ],
      ),
      ),
    );
  }

  Widget _more(BuildContext context, int n, double w) {
    return Container(
      width: w,
      height: w * 1.5,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(w * 0.08),
      ),
      child: Text(
        '+$n',
        style: WrappedType.caption(context, alpha: 0.9)
            .copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}
