import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';

/// What was read on one day of the recap calendar: every book, how long it was
/// read for and how far, and the rating of any finished that day.
Future<void> showRecapDaySheet({
  required BuildContext context,
  required MonthlyRecap recap,
  required int day,
  ValueChanged<int>? onBookTap,
}) {
  final entry = recap.calendar[day];
  if (entry == null || entry.books.isEmpty) return Future.value();

  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _RecapDaySheet(
      date: DateTime(recap.year, recap.month, day),
      entry: entry,
      onBookTap: onBookTap,
    ),
  );
}

class _RecapDaySheet extends StatelessWidget {
  final DateTime date;
  final RecapCalendarDay entry;

  /// Opens a book's page, once the sheet has closed. Null where there's no
  /// page to open.
  final ValueChanged<int>? onBookTap;

  const _RecapDaySheet({
    required this.date,
    required this.entry,
    this.onBookTap,
  });

  static const Color _starColor = Color(0xFFFBCB04);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final books = entry.books;
    final totalMinutes = entry.logged.values.fold(
      0,
      (sum, log) => sum + log.$1,
    );
    final subtitle = [
      '${books.length} ${books.length == 1 ? 'book' : 'books'}',
      if (totalMinutes > 0) MonthlyRecap.formatMinutes(totalMinutes),
    ].join(' · ');

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: theme.colorScheme.onSurfaceVariant.withAlpha(80),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      container: true,
                      header: true,
                      child: Text(
                        DateFormat('EEEE, MMMM d').format(date),
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Divider(height: .5, thickness: .25, color: theme.dividerColor),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.6,
          ),
          child: ListView.separated(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            itemCount: books.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final book = books[index];
              final row = _buildRow(theme, book);
              final tap = onBookTap;
              if (tap == null) return row;
              return Semantics(
                container: true,
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    Navigator.pop(context);
                    tap(book.id);
                  },
                  child: row,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRow(ThemeData theme, RecapBook book) {
    final log = entry.logged[book.id];
    final finished = entry.isFinished(book);
    final details = [
      if (log != null && log.$1 > 0) MonthlyRecap.formatMinutes(log.$1),
      if (log != null && log.$2 > 0)
        '${log.$2} ${log.$2 == 1 ? 'page' : 'pages'}',
    ].join(' · ');

    return Row(
      children: [
        SizedBox(
          width: 44,
          child: book.coverPath != null && book.coverPath!.isNotEmpty
              ? BookCover(
                  path: book.coverPath!,
                  semanticLabel: null,
                  shape: book.coverShape,
                  width: 44,
                )
              : Container(
                  width: 44,
                  height: 66,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(
                    Icons.menu_book,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (book.author.isNotEmpty)
                Text(
                  book.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              if (details.isNotEmpty || finished) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (finished) ...[
                      _finishedChip(theme, book),
                      if (details.isNotEmpty) const SizedBox(width: 8),
                    ],
                    if (details.isNotEmpty)
                      Flexible(
                        child: Text(
                          details,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _finishedChip(ThemeData theme, RecapBook book) {
    final rated = book.rating > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            rated ? Icons.star_rounded : Icons.check_rounded,
            size: 12,
            color: rated ? _starColor : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 3),
          Text(
            rated ? 'Finished · ${book.rating.toStringAsFixed(1)}' : 'Finished',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
