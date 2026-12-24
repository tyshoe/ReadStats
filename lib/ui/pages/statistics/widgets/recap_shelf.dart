import 'package:flutter/material.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_cover.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/large_text.dart';

/// The books the month finished: the best of them set apart as the book of
/// the month, when one clearly is, and the rest standing on a shelf.
class RecapShelf extends StatelessWidget {
  final MonthlyRecap recap;
  final ValueChanged<int>? onBookTap;

  const RecapShelf({super.key, required this.recap, this.onBookTap});

  /// The same star yellow the library rows and share cards use.
  static const Color starColor = Color(0xFFFBCB04);

  static const double _shelfCoverWidth = 78;

  /// A portrait cover's height at [_shelfCoverWidth]; square covers stand on
  /// the same line, shorter.
  static const double _shelfCoverHeight = _shelfCoverWidth * 1.5;

  @override
  Widget build(BuildContext context) {
    final featured = recap.bookOfTheMonth;
    final rest = [
      for (final book in recap.booksFinished)
        if (book.id != featured?.id) book,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (featured != null) _buildFeatured(context, featured),
        if (featured != null && rest.isNotEmpty) const SizedBox(height: 28),
        if (rest.isNotEmpty) _buildShelf(context, rest),
      ],
    );
  }

  Widget _tappable(RecapBook book, Widget child) {
    final tap = onBookTap;
    if (tap == null) return child;
    return Semantics(
      container: true,
      button: true,
      child: GestureDetector(
        onTap: () => tap(book.id),
        behavior: HitTestBehavior.opaque,
        child: child,
      ),
    );
  }

  Widget _buildFeatured(BuildContext context, RecapBook book) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return _tappable(
      book,
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          RecapCover(book: book, width: 96, radius: 8, shadow: true),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.workspace_premium,
                      size: 16,
                      color: starColor,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'BOOK OF THE MONTH',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  book.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
                if (book.author.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    book.author,
                    maxLines: linesOf(context),
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    RecapStars(rating: book.rating, size: 18),
                    Text(
                      book.rating.toStringAsFixed(1),
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (book.timesFinished > 1)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: _RereadMark(times: book.timesFinished),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The covers stand on a ledge that runs the width of the page; each title
  /// sits under its own book, below the ledge.
  Widget _buildShelf(BuildContext context, List<RecapBook> books) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return SizedBox(
      height: _shelfCoverHeight + 10 + growWithText(context, 52),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -20,
            right: -20,
            top: _shelfCoverHeight,
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    cs.onSurface.withValues(alpha: 0.16),
                    cs.onSurface.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: books.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final book = books[index];
              return _tappable(
                book,
                SizedBox(
                  width: hasLargeText(context)
                      ? growWithText(context, _shelfCoverWidth) * 0.75
                      : _shelfCoverWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: _shelfCoverHeight,
                        child: Align(
                          alignment: hasLargeText(context)
                              ? Alignment.bottomLeft
                              : Alignment.bottomCenter,
                          child: RecapCover(
                            book: book,
                            width: _shelfCoverWidth,
                            radius: 4,
                            shadow: true,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: growWithText(context, 14),
                        child: Row(
                          children: [
                            if (book.rating > 0) ...[
                              const Icon(
                                Icons.star_rounded,
                                size: 13,
                                color: starColor,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                book.rating.toStringAsFixed(1),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                            const Spacer(),
                            if (book.timesFinished > 1)
                              _RereadMark(times: book.timesFinished),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Expanded(
                        child: Text(
                          book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Finished more than once this month.
class _RereadMark extends StatelessWidget {
  final int times;

  const _RereadMark({required this.times});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      '×$times',
      semanticsLabel: 'Finished $times times',
      style: theme.textTheme.labelSmall?.copyWith(
        fontWeight: FontWeight.w800,
        color: theme.colorScheme.accentText,
      ),
    );
  }
}

/// Five stars, halves included, the unlit ones a faint version of the lit.
class RecapStars extends StatelessWidget {
  final double rating;
  final double size;

  const RecapStars({super.key, required this.rating, this.size = 16});

  @override
  Widget build(BuildContext context) {
    final unlit = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.15);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          if (rating >= i)
            Icon(Icons.star_rounded, size: size, color: RecapShelf.starColor)
          else if (rating >= i - 0.5)
            Stack(
              children: [
                Icon(Icons.star_rounded, size: size, color: unlit),
                Icon(
                  Icons.star_half_rounded,
                  size: size,
                  color: RecapShelf.starColor,
                ),
              ],
            )
          else
            Icon(Icons.star_rounded, size: size, color: unlit),
      ],
    );
  }
}
