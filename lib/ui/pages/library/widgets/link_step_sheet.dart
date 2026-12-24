import 'package:flutter/material.dart';
import 'package:read_stats/domain/library_completeness.dart';
import 'package:read_stats/ui/pages/library/widgets/link_states.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/large_text.dart';

/// What the reader chose at one step of "Link one by one".
enum LinkStep { link, skip, stop }

/// One step of linking books one by one: which book is next, how far
/// along, and how its edition will be found — then Choose edition (the
/// picker, then the update page, for this book alone), Skip, or Stop.
/// Dismissing the sheet stops.
Future<LinkStep> showLinkStepSheet({
  required BuildContext context,
  required BookCompleteness book,
  required int index,
  required int of,
}) async {
  final step = await showModalBottomSheet<LinkStep>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      final cs = theme.colorScheme;
      final muted = cs.onSurfaceVariant;
      final row = book.book;
      final cover = row['cover_path'] as String?;
      final link = linkStyle(cs, book.link);
      final by = switch (book.link) {
        OpenLibraryLink.work => 'Lists the editions of the book it’s linked to',
        OpenLibraryLink.isbn => 'Finds its edition by its ISBN',
        _ => 'Finds it by its title and author',
      };

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Handle bar ────────────────────────────────────────────────
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: muted.withAlpha(80),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ── Header ────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Link ${index + 1} of $of',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      Text(
                        'Choose the edition you have, then what to take',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: () => Navigator.pop(sheetContext, LinkStep.link),
                  child: const Text('Choose edition'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LinearProgressIndicator(
              value: of == 0 ? 0 : index / of,
              minHeight: 4,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),

          // ── The book ──────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              children: [
                if (cover != null && cover.isNotEmpty) ...[
                  BookCover(
                    path: cover,
                    semanticLabel: null,
                    shape: row['cover_shape'] as int?,
                    width: 48,
                    borderRadius: 4,
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row['title'] as String? ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        row['author'] as String? ?? '',
                        maxLines: linesOf(context),
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(link.icon, size: 16, color: link.color),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${link.label} · $by',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Skip / Stop ───────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(sheetContext, LinkStep.stop),
                  child: const Text('Stop'),
                ),
                const Spacer(),
                if (index + 1 < of)
                  TextButton.icon(
                    onPressed: () => Navigator.pop(sheetContext, LinkStep.skip),
                    icon: const Icon(Icons.skip_next, size: 18),
                    label: const Text('Skip this book'),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );
  return step ?? LinkStep.stop;
}
