import 'package:flutter/material.dart';
import 'package:read_stats/domain/library_completeness.dart';
import 'package:read_stats/ui/pages/library/widgets/link_states.dart';
import 'package:read_stats/ui/pages/series/widgets/series_strip.dart';

/// What the sheet's buttons can do.
enum BookCompletenessAction { chooseEdition, update, edit }

/// The action the sheet leads with for [book]: linking its edition while
/// it isn't fully linked, since that's what lets Open Library fill it in;
/// then updating while Open Library could add something; else editing.
BookCompletenessAction primaryActionFor(
  BookCompleteness book, {
  required bool canUpdate,
  Set<String>? available,
}) {
  // Open Library was found to have something: updating takes it (and
  // links the edition, for a book found by its ISBN).
  if (canUpdate && book.addable(available) > 0) {
    return BookCompletenessAction.update;
  }
  if (book.link != OpenLibraryLink.edition) {
    return BookCompletenessAction.chooseEdition;
  }
  return !book.complete && canUpdate
      ? BookCompletenessAction.update
      : BookCompletenessAction.edit;
}

/// One book's link to Open Library and the details it could fill in,
/// ticked or missing (marked "On Open Library" once checked and found).
/// The header's button is [primaryActionFor]; the link card under it
/// offers the others — choosing (or changing) the edition, updating, and
/// the edit page. Returns the action tapped, or null if dismissed.
Future<BookCompletenessAction?> showBookCompletenessSheet({
  required BuildContext context,
  required BookCompleteness book,
  required bool canUpdate,
  Set<String>? available,
}) {
  return showModalBottomSheet<BookCompletenessAction>(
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
      final done = seriesFinishedColor(cs);
      final link = linkStyle(cs, book.link);
      final primary = primaryActionFor(
        book,
        canUpdate: canUpdate,
        available: available,
      );
      final green = linkStyle(cs, OpenLibraryLink.edition).color;
      final fullyLinked = book.link == OpenLibraryLink.edition;

      String label(BookCompletenessAction a, {bool short = false}) =>
          switch (a) {
            BookCompletenessAction.chooseEdition =>
              fullyLinked ? 'Change edition' : 'Choose edition',
            BookCompletenessAction.update =>
              short ? 'Update' : 'Update from Open Library',
            BookCompletenessAction.edit => short ? 'Edit' : 'Edit book',
          };
      IconData icon(BookCompletenessAction a) => switch (a) {
        BookCompletenessAction.chooseEdition => Icons.link,
        BookCompletenessAction.update => Icons.sync,
        BookCompletenessAction.edit => Icons.edit,
      };
      final others = [
        for (final a in BookCompletenessAction.values)
          if (a != primary &&
              // Updating a book with nothing to look it up by finds nothing.
              (a != BookCompletenessAction.update || canUpdate))
            a,
      ];

      Widget group(String title) {
        final checks = book.checks;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                title,
                style: theme.textTheme.labelLarge?.copyWith(color: muted),
              ),
            ),
            for (final check in checks)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 7,
                ),
                child: Row(
                  children: [
                    Icon(
                      check.has ? Icons.check_circle : Icons.cancel,
                      size: 20,
                      color: check.has ? done : muted.withValues(alpha: 0.6),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        check.label,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: check.has ? null : muted,
                        ),
                      ),
                    ),
                    if (!check.has)
                      // Once checked, what Open Library has is told apart
                      // from what nobody has yet.
                      available?.contains(check.label) ?? false
                          ? Text(
                              'On Open Library',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: green,
                                fontWeight: FontWeight.w600,
                              ),
                            )
                          : Text(
                              'Missing',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: muted,
                              ),
                            ),
                  ],
                ),
              ),
          ],
        );
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Handle bar ────────────────────────────────────────────────
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: muted.withAlpha(80),
              borderRadius: BorderRadius.circular(2),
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
                          book.book['title'] as String? ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      Text(
                        book.complete
                            ? 'All ${book.of} details'
                            : '${book.has} of ${book.of} details',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: () => Navigator.pop(sheetContext, primary),
                  child: Text(label(primary, short: true)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),

          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.65,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 8),
              children: [
                // ── Open Library link ─────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Material(
                    color: link.color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(link.icon, size: 22, color: link.color),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      link.label,
                                      style: theme.textTheme.bodyLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      link.meaning,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: muted),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (others.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(left: 22),
                              child: Wrap(
                                spacing: 4,
                                children: [
                                  for (final a in others)
                                    TextButton.icon(
                                      onPressed: () =>
                                          Navigator.pop(sheetContext, a),
                                      icon: Icon(icon(a), size: 18),
                                      label: Text(label(a)),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                group('From Open Library'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Text(
                    'Title, author, format, series, ratings, reading dates '
                    "and reviews aren't counted.",
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      );
    },
  );
}
