import 'package:flutter/material.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/ui/pages/book/widgets/detail_section.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';

/// A book that could be read next: its cover, with its length beneath —
/// Library's Up next strip and the Sessions timer's next-book strip.
///
/// The order reads left to right, so the covers carry no numbers (a number on
/// a cover reads as a rating or a series number), and no title, which at this
/// width would be cut to a word or two. A book without a cover shows its
/// title on the placeholder.
class UpNextCover extends StatelessWidget {
  final Map<String, dynamic> book;
  final double width;
  final VoidCallback onTap;

  /// Whether the cover flies into the book page. Off where the tap doesn't
  /// open the book — and where the same book may show on another tab, as two
  /// heroes with one tag on a page aren't allowed.
  final bool hero;

  const UpNextCover({
    super.key,
    required this.book,
    required this.width,
    required this.onTap,
    this.hero = true,
  });

  /// How long the book is — the one figure that helps choose what's next.
  /// "320 pages", or the listening time for an audiobook.
  String? _length() {
    if (book['book_type_id'] == BookType.audiobook) {
      final minutes = (book['duration_minutes'] as int?) ?? 0;
      return minutes > 0 ? DetailFormat.time(minutes) : null;
    }
    final pages = (book['page_count'] as int?) ?? 0;
    return pages > 0 ? '${DetailFormat.number(pages)} pages' : null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final cover = book['cover_path'] as String?;
    final title = book['title'] as String? ?? '';
    final placeholder = Container(
      color: cs.surfaceContainerHighest,
      padding: const EdgeInsets.all(6),
      alignment: Alignment.topLeft,
      child: Text(
        title,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall,
      ),
    );

    // The title isn't printed (the cover carries it), so it's read out.
    return Semantics(
      label: title,
      button: true,
      child: SizedBox(
      width: width,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The stand-in's printed title would be the label over again.
            ExcludeSemantics(
              child: SizedBox(
              width: width,
              height: width * 1.5,
              child: cover != null && cover.isNotEmpty
                  ? BookCoverHero(
                      bookId: hero ? book['id'] as int? : null,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: BookCoverFill(
                          path: cover,
                          semanticLabel: null,
                          shape: book['cover_shape'] as int?,
                          fallback: placeholder,
                        ),
                      ),
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: placeholder,
                    ),
              ),
            ),
            if (_length() case final length?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  length,
                  maxLines: 1,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}
