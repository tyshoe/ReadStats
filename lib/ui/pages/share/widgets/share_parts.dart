import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/ui/pages/share/share_look.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';

// The pieces share cards are built from, so a book, a month and a ranking
// come out looking like one family. They take their colors from a ShareLook,
// never from the app's theme.

/// A book as a share card draws it.
class ShareBook {
  final String title;
  final String author;
  final String? coverPath;
  final int? coverShape;

  /// 0 when unrated.
  final double rating;

  /// How many times it was finished, over the period shared.
  final int times;

  const ShareBook({
    required this.title,
    this.author = '',
    this.coverPath,
    this.coverShape,
    this.rating = 0,
    this.times = 1,
  });

  /// A books row with its cover path already resolved.
  factory ShareBook.fromRow(Map<String, dynamic> row) => ShareBook(
    title: (row['title'] as String? ?? '').trim(),
    author: (row['author'] as String? ?? '').trim(),
    coverPath: row['cover_path'] as String?,
    coverShape: row['cover_shape'] as int?,
    rating: (row['rating'] as num?)?.toDouble() ?? 0,
  );

  factory ShareBook.fromRecap(RecapBook book) => ShareBook(
    title: book.title,
    author: book.author,
    coverPath: book.coverPath,
    coverShape: book.coverShape,
    rating: book.rating,
    times: book.timesFinished,
  );

  bool get hasCover => coverPath?.isNotEmpty == true;

  double get aspect =>
      CoverShape.aspectRatio(hasCover ? coverShape : CoverShape.portrait);
}

/// A whole cover, never cropped, at most [maxWidth] × [maxHeight]. A book
/// with no art gets a plain jacket with its title and author set on it.
class ShareCover extends StatelessWidget {
  final ShareBook book;
  final double maxWidth;
  final double maxHeight;
  final bool shadow;

  /// See [CoverSemantics.label]: the title too when the reader has turned it
  /// off on the card.
  final String? semanticLabel;

  const ShareCover({
    super.key,
    required this.book,
    required this.semanticLabel,
    required this.maxWidth,
    required this.maxHeight,
    this.shadow = true,
  });

  /// The size it will come out at.
  static Size sizeOf(ShareBook book, double maxWidth, double maxHeight) {
    final w = math.min(maxWidth, maxHeight * book.aspect);
    return Size(w, w / book.aspect);
  }

  @override
  Widget build(BuildContext context) {
    final size = sizeOf(book, maxWidth, maxHeight);
    final radius = BorderRadius.circular((size.width * 0.04).clamp(2, 9));
    final jacket = _Jacket(book: book, width: size.width);
    return CoverSemantics(
      label: semanticLabel,
      child: Container(
        width: size.width,
        height: size.height,
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: shadow
              ? [
                  // A wide one to lift it, a tight one where it would touch.
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.32),
                    blurRadius: size.width * 0.18,
                    offset: Offset(0, size.width * 0.08),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.24),
                    blurRadius: size.width * 0.035,
                    offset: Offset(0, size.width * 0.012),
                  ),
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: book.hasCover
              ? Image.file(
                  File(book.coverPath!),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  cacheWidth:
                      (size.width * MediaQuery.devicePixelRatioOf(context))
                          .round(),
                  errorBuilder: (_, _, _) => jacket,
                )
              : jacket,
        ),
      ),
    );
  }
}

class _Jacket extends StatelessWidget {
  final ShareBook book;
  final double width;

  const _Jacket({required this.book, required this.width});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ink = cs.onSurface;
    final color = Color.alphaBlend(ink.withValues(alpha: 0.15), cs.surface);
    // Too small for a title: the initial, as elsewhere in the app.
    if (width < 72) {
      return ColoredBox(
        color: color,
        child: Center(
          child: Text(
            book.title.isEmpty
                ? '?'
                : book.title.characters.first.toUpperCase(),
            style: TextStyle(
              fontSize: width * 0.42,
              fontWeight: FontWeight.w800,
              color: ink.withValues(alpha: 0.75),
              shadows: const [],
            ),
          ),
        ),
      );
    }
    final pad = width * 0.1;
    return Container(
      color: color,
      padding: EdgeInsets.fromLTRB(pad * 1.5, pad, pad, pad),
      foregroundDecoration: BoxDecoration(
        // The fold by the spine.
        border: Border(
          left: BorderSide(
            color: ink.withValues(alpha: 0.12),
            width: width * 0.045,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.topLeft,
              child: Text(
                book.title,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: width * (book.title.length > 40 ? 0.105 : 0.135),
                  fontWeight: FontWeight.w800,
                  height: 1.12,
                  letterSpacing: -0.3,
                  color: ink,
                  shadows: const [],
                ),
              ),
            ),
          ),
          if (book.author.isNotEmpty)
            Text(
              book.author,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: width * 0.07,
                fontWeight: FontWeight.w600,
                color: ink.withValues(alpha: 0.75),
                shadows: const [],
              ),
            ),
        ],
      ),
    );
  }
}

/// Five stars, the last filled to the rating's fraction.
class ShareStars extends StatelessWidget {
  final double rating;
  final double size;
  final ShareLook look;

  const ShareStars({
    super.key,
    required this.rating,
    required this.look,
    this.size = 30,
  });

  @override
  Widget build(BuildContext context) {
    Widget row(Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 5; i++)
          Icon(Icons.star_rounded, size: size, color: color),
      ],
    );
    return Stack(
      children: [
        row(look.faint),
        ClipRect(
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: (rating / 5).clamp(0, 1),
            child: row(look.star),
          ),
        ),
      ],
    );
  }
}

/// "★ 4.5", for under a small cover.
class ShareMiniRating extends StatelessWidget {
  final double rating;
  final double size;
  final ShareLook look;

  const ShareMiniRating({
    super.key,
    required this.rating,
    required this.look,
    this.size = 11,
  });

  static String format(double r) =>
      r == r.roundToDouble() ? '${r.round()}' : '$r';

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, size: size * 1.25, color: look.star),
        const SizedBox(width: 1),
        Text(
          format(rating),
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w700,
            height: 1.1,
          ),
        ),
      ],
    );
  }
}

/// The small caps line over a card's main thing.
class ShareOverline extends StatelessWidget {
  final String text;
  final ShareLook look;
  final TextAlign align;

  const ShareOverline(
    this.text, {
    super.key,
    required this.look,
    this.align = TextAlign.center,
  });

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    textAlign: align,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.8,
      color: look.accent == look.ink ? look.muted : look.accent,
    ),
  );
}

/// A figure over what it counts.
typedef ShareFigure = ({String value, String label});

/// Two to four figures side by side.
class ShareFigures extends StatelessWidget {
  final List<ShareFigure> figures;
  final ShareLook look;

  const ShareFigures({super.key, required this.figures, required this.look});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final f in figures)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      f.value,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        height: 1.15,
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    f.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: look.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Books standing on shelves, as many to a shelf as makes them largest in the
/// room there is. Covers keep their own shape and line up along the bottom.
class ShareShelves extends StatelessWidget {
  final List<ShareBook> books;
  final Size box;
  final ShareLook look;
  final bool ratings;

  const ShareShelves({
    super.key,
    required this.books,
    required this.box,
    required this.look,
    this.ratings = true,
  });

  static const double _gap = 9;
  static const double _plank = 4;

  /// The ratings under two or three large covers are larger too.
  double get _ratingSize => books.length <= 3 ? 18 : 11;
  double get _ratingHeight => _ratingSize * 1.55;

  static const double _rowGap = 11;

  /// Smaller than this, a cover stops being one.
  static const double _minWidth = 29;

  @override
  Widget build(BuildContext context) {
    bool hasNote(ShareBook b) => b.times > 1 || ratings && b.rating > 0;
    final noted = books.any(hasNote);
    final under = _plank + (noted ? _ratingHeight : 0);

    // The widest covers can be with [count] books, and how many to a shelf.
    (double, int) solve(int count) {
      var best = (0.0, 1);
      for (var columns = 1; columns <= 10; columns++) {
        final rows = (count / columns).ceil();
        final byWidth = (box.width - _gap * (columns - 1)) / columns;
        final byHeight =
            ((box.height - (rows - 1) * _rowGap) / rows - under) * 2 / 3;
        final width = math.min(byWidth, byHeight);
        if (width > best.$1) best = (width, columns);
      }
      return best;
    }

    var count = books.length;
    var (width, columns) = solve(count);
    while (width < _minWidth && count > 8) {
      count--;
      (width, columns) = solve(count);
    }
    // One cover gives way to the "+12".
    final shown = books.take(count < books.length ? count - 1 : count).toList();

    Widget shelf(int start) {
      final end = math.min(start + columns, count);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = start; i < end; i++) ...[
                if (i > start) const SizedBox(width: _gap),
                if (i < shown.length)
                  ShareCover(
                    book: shown[i],
                    semanticLabel: shown[i].title,
                    maxWidth: width,
                    maxHeight: width * 1.5,
                  )
                else
                  _more(width, books.length - shown.length),
              ],
            ],
          ),
          Container(
            height: _plank,
            decoration: BoxDecoration(
              color: look.ink.withValues(alpha: 0.32),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          if (noted)
            SizedBox(
              height: _ratingHeight,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = start; i < end; i++) ...[
                    if (i > start) const SizedBox(width: _gap),
                    SizedBox(
                      width: width,
                      child: i < shown.length && hasNote(shown[i])
                          ? FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.bottomCenter,
                              child: _note(shown[i]),
                            )
                          : null,
                    ),
                  ],
                ],
              ),
            ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var start = 0; start < count; start += columns) ...[
          if (start > 0) const SizedBox(height: _rowGap),
          shelf(start),
        ],
      ],
    );
  }

  /// Under a book: its rating, and "×2" when it was finished twice, or the
  /// books on the shelves wouldn't add up to the count over them.
  Widget _note(ShareBook book) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (ratings && book.rating > 0)
        ShareMiniRating(rating: book.rating, look: look, size: _ratingSize),
      if (book.times > 1) ...[
        if (ratings && book.rating > 0) const SizedBox(width: 5),
        Text(
          '×${book.times}',
          style: TextStyle(
            fontSize: _ratingSize,
            height: 1.1,
            fontWeight: FontWeight.w800,
            color: look.muted,
          ),
        ),
      ],
    ],
  );

  Widget _more(double width, int count) => Container(
    width: width,
    height: width * 1.5,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: look.ink.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular((width * 0.04).clamp(2, 9)),
    ),
    child: Text(
      '+$count',
      style: TextStyle(
        fontSize: (width * 0.32).clamp(11, 30),
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

/// The app's mark, the same on every card.
class ShareBrand extends StatelessWidget {
  final ShareLook look;

  const ShareBrand({super.key, required this.look});

  static const double height = 25;

  @override
  Widget build(BuildContext context) {
    final color = look.ink.withValues(alpha: look.transparent ? 1 : 0.85);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/icon/readstats_white.png',
          excludeFromSemantics: true,
          width: height,
          height: height,
          cacheWidth: 100,
          color: color,
        ),
        const SizedBox(width: 6),
        Text(
          'ReadStats',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
            height: 1.2,
            color: color,
          ),
        ),
      ],
    );
  }
}
