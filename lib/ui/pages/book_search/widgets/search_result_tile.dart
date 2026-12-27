import 'package:flutter/material.dart';
import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/services/book_search_service.dart';

/// One Open Library result: cover, title and author, then what helps pick
/// the right one — first published, length, how many editions there are to
/// choose from, readers' rating — and whether it's already in the library.
class SearchResultTile extends StatelessWidget {
  const SearchResultTile({
    super.key,
    required this.result,
    required this.onTap,
    this.owned = const [],
    this.ownsEdition = false,
  });

  final BookSearchResult result;
  final VoidCallback onTap;

  /// The copies of this book already in the library.
  final List<Book> owned;

  /// One of them is the very edition an ISBN found.
  final bool ownsEdition;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = theme.colorScheme.onSurfaceVariant;
    final small = theme.textTheme.bodySmall?.copyWith(color: secondary);
    final edition = result.edition;
    final editions = result.editionCount;

    final meta = <String>[
      if (result.firstPublishYear != null) '${result.firstPublishYear}',
      if (result.pageCount != null) '${result.pageCount} pages',
      // A found edition is already chosen; how many others there are
      // doesn't matter then.
      if (edition == null && editions != null && editions > 1)
        '${_compact(editions)} editions',
    ];
    final editionLine = edition == null
        ? null
        : [
            if (edition.publisher != null) edition.publisher!,
            if (edition.year != null) '${edition.year}',
          ].join(' · ');

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 64,
              height: 96,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: result.thumbnailUrl != null
                    ? Image.network(
                        result.thumbnailUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _placeholder(theme),
                      )
                    : _placeholder(theme),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                  if (result.author.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      result.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: secondary,
                      ),
                    ),
                  ],
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(meta.join(' · '), style: small),
                  ],
                  if (editionLine != null && editionLine.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'This edition: $editionLine',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: small,
                    ),
                  ],
                  if (result.ratingsAverage != null) ...[
                    const SizedBox(height: 4),
                    _Rating(
                      average: result.ratingsAverage!,
                      count: result.ratingsCount,
                    ),
                  ],
                  if (owned.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    InLibraryBadge(
                      ownsEdition
                          ? 'You have this edition'
                          : owned.length > 1
                          ? 'In library · ${owned.length} copies'
                          : 'In library · ${owned.single.shelfName ?? 'Library'}',
                    ),
                  ],
                ],
              ),
            ),
            // On to its editions; a found edition goes straight to the form.
            if (edition == null)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 36),
                child: Icon(Icons.chevron_right, color: secondary),
              ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder(ThemeData theme) {
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.menu_book,
          size: 24,
          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}

class _Rating extends StatelessWidget {
  const _Rating({required this.average, this.count});

  final double average;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final amber = Colors.amber.shade600;
    return Row(
      children: [
        Icon(Icons.star_rounded, size: 15, color: amber),
        const SizedBox(width: 3),
        Text(
          average.toStringAsFixed(1),
          style: theme.textTheme.bodySmall?.copyWith(
            color: amber,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 4),
          Text(
            count == 1 ? '1 rating' : '${_compact(count!)} ratings',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

/// "In library · Finished": adding it again would make a second copy.
class InLibraryBadge extends StatelessWidget {
  const InLibraryBadge(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 2, 8, 2),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle, size: 13, color: scheme.onTertiaryContainer),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onTertiaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 1234 as "1.2k", 1500000 as "1.5M".
String _compact(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 10000) return '${(n / 1000).round()}k';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
  return '$n';
}
