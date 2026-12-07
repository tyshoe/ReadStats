import 'package:flutter/material.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/repositories/planner_repository.dart';
import 'package:read_stats/ui/pages/book/widgets/detail_section.dart';
import 'package:read_stats/ui/pages/library/widgets/planner_banner.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';

/// What the reader means to read after their current books: the reading
/// planner's queue, in its order, under the Currently Reading shelf.
///
/// Books in the planner that have since been started are left out — they're
/// already in the list above. With nothing queued it becomes the planner
/// banner, so the planner can be found from the shelf people visit most.
/// Follows planner and book changes made anywhere.
class UpNextSection extends StatefulWidget {
  /// The library's books, covers resolved, to look queued books up in.
  final List<Map<String, dynamic>> books;
  final void Function(Map<String, dynamic> book) onOpenBook;
  final VoidCallback onOpenPlanner;

  const UpNextSection({
    super.key,
    required this.books,
    required this.onOpenBook,
    required this.onOpenPlanner,
  });

  @override
  State<UpNextSection> createState() => _UpNextSectionState();
}

class _UpNextSectionState extends State<UpNextSection> {
  static const _coverWidth = 72.0;

  final _repository = PlannerRepository();

  /// Queued book ids, in planner order. Null until the first load.
  List<int>? _queue;

  @override
  void initState() {
    super.initState();
    DatabaseHelper.plannerChanged.addListener(_load);
    DatabaseHelper.booksChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    DatabaseHelper.plannerChanged.removeListener(_load);
    DatabaseHelper.booksChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final entries = await _repository.getPlannerBooks();
    if (!mounted) return;
    setState(() => _queue = [for (final e in entries) e.bookId]);
  }

  @override
  Widget build(BuildContext context) {
    final queue = _queue;
    if (queue == null) return const SizedBox.shrink();

    final byId = {for (final b in widget.books) b['id'] as int: b};
    final upNext = queue
        .map((id) => byId[id])
        .nonNulls
        .where((b) => b['shelf_id'] != Shelf.currentlyReading)
        .toList();

    if (upNext.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 0),
        child: PlannerBanner(onTap: widget.onOpenPlanner),
      );
    }

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Heading in the book page's section style: name, count, and the
          // way through to the full planner.
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Row(
              children: [
                Text(
                  'Up next',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${upNext.length}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: widget.onOpenPlanner,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Planner',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: cs.primary,
                          ),
                        ),
                        Icon(Icons.chevron_right, size: 18, color: cs.primary),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: _coverWidth * 1.5 + 22,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              itemCount: upNext.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => _UpNextTile(
                book: upNext[i],
                width: _coverWidth,
                onTap: () => widget.onOpenBook(upNext[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A queued book: its cover, with its length beneath. The queue's
/// order reads left to right, so the covers carry no numbers (a number on a
/// cover reads as a rating or a series number), and no title, which at this
/// width would be cut to a word or two. A book without a cover shows its
/// title on the placeholder.
class _UpNextTile extends StatelessWidget {
  final Map<String, dynamic> book;
  final double width;
  final VoidCallback onTap;

  const _UpNextTile({
    required this.book,
    required this.width,
    required this.onTap,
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
            SizedBox(
              width: width,
              height: width * 1.5,
              child: cover != null && cover.isNotEmpty
                  ? BookCoverHero(
                      bookId: book['id'] as int?,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: BookCoverFill(
                          path: cover,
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
