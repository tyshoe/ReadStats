import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/domain/series_progress.dart';
import 'package:read_stats/ui/pages/book/widgets/detail_section.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/book_type.dart';
import 'package:read_stats/ui/widgets/large_text.dart';

/// The book being reviewed, as a card: its cover over a blur of itself, with
/// the title, author, and a few lines of context — its place in a series,
/// format and length, and when it was read.
class ReviewBookHeader extends StatelessWidget {
  final Map<String, dynamic> book;
  final DateFormat dateFormat;

  const ReviewBookHeader({
    super.key,
    required this.book,
    required this.dateFormat,
  });

  static const _coverWidth = 92.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final path = book['cover_path'] as String?;
    final cover = path != null && path.isNotEmpty ? path : null;
    final onArt = cover != null;

    // Over the darkened art the text is white; without art, the theme's.
    final strong = onArt ? Colors.white : cs.onSurface;
    final muted = onArt
        ? Colors.white.withValues(alpha: 0.85)
        : cs.onSurfaceVariant;
    final author = (book['author'] as String? ?? '').trim();
    final (typeIcon, _) = bookTypeDetails(book['book_type_id'] as int?);

    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(icon, size: 15, color: muted),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: linesOf(context),
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ),
        ],
      ),
    );

    final series = _series();
    final format = _format();
    final read = _read();

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        children: [
          Positioned.fill(
            child: onArt
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(
                          sigmaX: 30,
                          sigmaY: 30,
                          tileMode: TileMode.clamp,
                        ),
                        child: Image.file(
                          File(cover),
                          excludeFromSemantics: true,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              ColoredBox(color: cs.surfaceContainerHighest),
                        ),
                      ),
                      // Enough that the text reads over a white cover.
                      ColoredBox(color: Colors.black.withValues(alpha: 0.6)),
                    ],
                  )
                : DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          cs.primary.withValues(alpha: 0.25),
                          cs.surfaceContainerHigh,
                        ],
                      ),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.4),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: onArt
                      ? BookCover(
                          path: cover,
                          semanticLabel: null,
                          shape: book['cover_shape'] as int?,
                          width: _coverWidth,
                          borderRadius: 8,
                        )
                      : Container(
                          width: _coverWidth,
                          height: _coverWidth * 1.5,
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            typeIcon,
                            size: 32,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book['title'] as String? ?? '',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                          color: strong,
                        ),
                      ),
                      if (author.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          author,
                          maxLines: linesOf(context),
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: muted,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      if (series != null)
                        line(Icons.collections_bookmark, series),
                      line(typeIcon, format),
                      if (read != null) line(Icons.event, read),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "Book 2 · Red Rising Saga", or just the series without a number.
  String? _series() {
    final name = (book['series_name'] as String? ?? '').trim();
    if (name.isEmpty) return null;
    final position = (book['series_position'] as num?)?.toDouble();
    return position == null
        ? name
        : '${SeriesProgress.label(position)} · $name';
  }

  /// "Paperback · 386 pages · 2015", leaving out what isn't known.
  String _format() {
    final (_, type) = bookTypeDetails(book['book_type_id'] as int?);
    String? length;
    if (book['book_type_id'] == BookType.audiobook) {
      final mins = (book['duration_minutes'] as int?) ?? 0;
      if (mins > 0) length = DetailFormat.time(mins);
    } else {
      final pages = (book['page_count'] as int?) ?? 0;
      if (pages > 0) {
        length =
            '${DetailFormat.number(pages)} ${pages == 1 ? 'page' : 'pages'}';
      }
    }
    final year = book['first_published'] as int?;
    return [type, ?length, if (year != null) '$year'].join(' · ');
  }

  /// "Finished Mar 4, 2026 · 12 days", or when it was started.
  String? _read() {
    final start = DetailFormat.parse(book['date_started']);
    final finish = DetailFormat.parse(book['date_finished']);
    if (finish != null) {
      final finished = 'Finished ${dateFormat.format(finish)}';
      if (start == null || start.isAfter(finish)) return finished;
      // Counted as the book page counts them.
      final days = DetailFormat.daysTaken(start, finish);
      return '$finished · $days ${days == 1 ? 'day' : 'days'}';
    }
    if (start != null) return 'Started ${dateFormat.format(start)}';
    return null;
  }
}
