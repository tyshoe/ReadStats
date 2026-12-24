import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_cover.dart';
import 'package:read_stats/ui/widgets/large_text.dart';

/// Where the month went, book by book: one bar cut into slices of each
/// book's own cover, as wide as its share of the month, and the books listed
/// under it with what they took.
///
/// Measured in time when the month was timed, else in pages, else in
/// sessions — whatever the reader actually logs.
class RecapTimeSplit extends StatelessWidget {
  final MonthlyRecap recap;
  final ValueChanged<int>? onBookTap;

  const RecapTimeSplit({super.key, required this.recap, this.onBookTap});

  /// Books drawn as their own slice; the rest share one.
  static const int _maxSlices = 5;

  int _valueOf(RecapBookTime t) => recap.minutes > 0
      ? t.minutes
      : recap.pages > 0
      ? t.pages
      : t.sessions;

  String _format(int value) => recap.minutes > 0
      ? MonthlyRecap.formatMinutes(value)
      : recap.pages > 0
      ? '${NumberFormat('#,###').format(value)} p'
      : '$value ${value == 1 ? 'session' : 'sessions'}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final entries = [
      for (final t in recap.timeByBook)
        if (_valueOf(t) > 0) t,
    ];
    if (entries.isEmpty) return const SizedBox.shrink();

    final total = entries.fold(0, (sum, t) => sum + _valueOf(t));
    final shown = entries.take(_maxSlices).toList();
    final others = entries.skip(_maxSlices).toList();
    final othersValue = others.fold(0, (sum, t) => sum + _valueOf(t));

    // Every slice keeps a sliver of width, so a book read for ten minutes in
    // a forty-hour month is still there to see.
    int flex(int value) => (value * 1000 / total).round().clamp(12, 1000);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The rows below say all of it in words.
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 72,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < shown.length; i++) ...[
                    if (i > 0) const SizedBox(width: 3),
                    Expanded(
                      flex: flex(_valueOf(shown[i])),
                      child: _Slice(book: shown[i].book),
                    ),
                  ],
                  if (othersValue > 0) ...[
                    const SizedBox(width: 3),
                    Expanded(
                      flex: flex(othersValue),
                      child: ColoredBox(color: cs.surfaceContainerHighest),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        for (final t in shown)
          _buildRow(context, theme, t, _valueOf(t) / total),
        if (others.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '+ ${others.length} more '
              '${others.length == 1 ? 'book' : 'books'} · '
              '${_format(othersValue)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRow(
    BuildContext context,
    ThemeData theme,
    RecapBookTime t,
    double share,
  ) {
    final cs = theme.colorScheme;
    final tap = onBookTap;
    return Semantics(
      container: true,
      button: tap != null,
      child: InkWell(
        onTap: tap == null ? null : () => tap(t.book.id),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              SizedBox(
                width: 30,
                child: Center(
                  child: RecapCover(book: t.book, width: 28, radius: 3),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.book.title,
                      maxLines: linesOf(context),
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (t.book.author.isNotEmpty)
                      Text(
                        t.book.author,
                        maxLines: linesOf(context),
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _format(_valueOf(t)),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${(share * 100).round()}%',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A book's cover cropped to whatever slice of the bar it was given.
class _Slice extends StatelessWidget {
  final RecapBook book;

  const _Slice({required this.book});

  @override
  Widget build(BuildContext context) {
    final path = book.coverPath;
    final placeholder = RecapCoverPlaceholder(book: book);
    if (path == null || path.isEmpty) return placeholder;
    return Image.file(
      File(path),
      fit: BoxFit.cover,
      cacheWidth: 240,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}
