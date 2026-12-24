import 'package:flutter/material.dart';
import 'package:read_stats/domain/library_completeness.dart';
import 'package:read_stats/ui/pages/library/widgets/segment_bar.dart';
import 'package:read_stats/ui/pages/series/widgets/series_strip.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/edition_completeness.dart';

/// How each way a book can be tied to Open Library looks and reads, the
/// same everywhere it shows: the book list's icon, the book sheet's header,
/// the summary's notes and [showLinkStatesSheet]. Three looks — fully
/// linked, linked without an edition, not linked — each with its own glyph
/// as well as its own colour, so they read apart without colour too. A
/// book not linked looks the same with or without an ISBN; only its
/// [meaning] (what to do about it) differs.
({IconData icon, Color color, String label, String meaning}) linkStyle(
  ColorScheme cs,
  OpenLibraryLink link,
) => switch (link) {
  OpenLibraryLink.edition => (
    icon: Icons.link,
    color: seriesFinishedColor(cs),
    label: 'Fully linked',
    meaning:
        'Linked to your own edition. Update can fill in everything Open '
        'Library has: the cover, pages, ISBN and publisher of your copy, '
        "and the book's description, series and first-published year.",
  ),
  OpenLibraryLink.work => (
    icon: Icons.add_link,
    color: EditionCompletenessBadge.colorFor(cs, 6, 7),
    label: 'Linked, no edition',
    meaning:
        "Linked to the book but not to your copy, so only the book's own "
        'details (author, series, description) can be updated, not your '
        "copy's cover, pages or ISBN. Link it to your edition to fill those "
        'in too.',
  ),
  OpenLibraryLink.isbn => (
    icon: Icons.link_off,
    color: cs.onSurfaceVariant,
    label: 'Not linked',
    meaning:
        'Not linked yet. Its ISBN finds your edition straight away; link it '
        'and Open Library fills in what it has.',
  ),
  OpenLibraryLink.none => (
    icon: Icons.link_off,
    color: cs.onSurfaceVariant,
    label: 'Not linked',
    meaning:
        'Not linked yet. Link it to find your edition by its title and '
        'author, and Open Library fills in what it has.',
  ),
};

/// A link state's colour in a bar: its own, except not linked, which is a
/// soft grey so the bar's empty part reads as empty.
Color linkBarColor(ColorScheme cs, OpenLibraryLink link) => link.linked
    ? linkStyle(cs, link).color
    : cs.onSurfaceVariant.withValues(alpha: 0.3);

/// What each link state means and how many books are in it, with a bar
/// splitting the library between them. Opened from the "Linked to Open
/// Library" score.
Future<void> showLinkStatesSheet({
  required BuildContext context,
  required LibraryCompleteness library,
}) {
  return showModalBottomSheet<void>(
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
      final total = library.books.length;
      final notLinked = library.books.length - library.linked;
      // Not linked counts both kinds, with or without an ISBN.
      final rows = [
        (
          link: OpenLibraryLink.edition,
          style: linkStyle(cs, OpenLibraryLink.edition),
          count: library.count(OpenLibraryLink.edition),
        ),
        (
          link: OpenLibraryLink.work,
          style: linkStyle(cs, OpenLibraryLink.work),
          count: library.count(OpenLibraryLink.work),
        ),
        (
          link: OpenLibraryLink.none,
          style: (
            icon: Icons.link_off,
            color: muted,
            label: 'Not linked',
            meaning:
                'Not linked yet. Tap Link on a book to choose its edition '
                '(found straight away by its ISBN, else by title and '
                'author), then take what Open Library has for it.',
          ),
          count: notLinked,
        ),
      ];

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
                          'Linked to Open Library',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      Text(
                        '${library.linked} of $total '
                        '${total == 1 ? 'book' : 'books'} · what each means',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text('Done'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── The split, in the states' colours ─────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentBar(
              legend: false,
              segments: [
                for (final row in rows)
                  (
                    count: row.count,
                    color: linkBarColor(cs, row.link),
                    label: row.style.label,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),

          // ── Each state ────────────────────────────────────────────────
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.6,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                for (final row in rows)
                  _StateRow(style: row.style, count: row.count),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(
                    'Linking lets "Update from Open Library" fill in a '
                    "book's missing details. Nothing changes until you "
                    'choose what to take.',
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

class _StateRow extends StatelessWidget {
  final ({IconData icon, Color color, String label, String meaning}) style;
  final int count;

  const _StateRow({required this.style, required this.count});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final none = count == 0;
    return Opacity(
      opacity: none ? 0.55 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: style.color.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(style.icon, size: 20, color: style.color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          style.label,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '$count',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: none
                              ? cs.onSurfaceVariant
                              : cs.readable(style.color),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    style.meaning,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
