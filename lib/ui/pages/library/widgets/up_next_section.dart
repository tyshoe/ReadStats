import 'package:flutter/material.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/repositories/planner_repository.dart';
import 'package:read_stats/domain/chart_descriptions.dart';
import 'package:read_stats/ui/pages/library/widgets/planner_banner.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/tap_area.dart';
import 'package:read_stats/ui/widgets/up_next_cover.dart';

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
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Heading in the book page's section style: name, count, and the
          // way through to the full planner.
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Row(
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Up next',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${upNext.length}',
                  semanticsLabel: spokenCount(upNext.length, 'book'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                TapArea(
                  child: Semantics(
                    button: true,
                    child: InkWell(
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
                                color: cs.accentText,
                              ),
                            ),
                            Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: cs.accentText,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: _coverWidth * 1.5 + 4 + growWithText(context, 18),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              itemCount: upNext.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => UpNextCover(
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
