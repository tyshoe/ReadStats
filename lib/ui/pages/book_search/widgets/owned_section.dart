import 'package:flutter/material.dart';
import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/book_type.dart';

/// The reader's own copies, above the ones they could add: seeing them first
/// stops a book being added twice by accident, and tapping one opens it. Ends
/// in a line and the heading for what follows, Open Library's own. The heading
/// closes it, for a reader who only wants to see what they could add.
class OwnedSection extends StatefulWidget {
  const OwnedSection({
    super.key,
    required this.books,
    required this.onOpen,
  });

  final List<Book> books;
  final ValueChanged<Book> onOpen;

  @override
  State<OwnedSection> createState() => _OwnedSectionState();
}

class _OwnedSectionState extends State<OwnedSection>
    with AutomaticKeepAliveClientMixin {
  /// As many as leave the search results in sight.
  static const _few = 2;

  bool _open = true;
  bool _all = false;

  /// Stays as the reader left it when scrolled past.
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final books = widget.books;
    final shown = _all || books.length <= _few + 1 ? books : books.take(_few);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          expanded: _open,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: _SectionTitle(
                        'In Your Library · ${books.length}',
                      ),
                    ),
                    AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.expand_more,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          alignment: Alignment.topCenter,
          child: !_open
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, book) in shown.indexed) ...[
                        if (i > 0) const SizedBox(height: 8),
                        _OwnedTile(
                          book: book,
                          onTap: () => widget.onOpen(book),
                        ),
                      ],
                      if (shown.length < books.length)
                        TextButton(
                          onPressed: () => setState(() => _all = true),
                          child: Text('Show All ${books.length}'),
                        ),
                    ],
                  ),
                ),
        ),
        const Divider(height: 1, thickness: 1),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: _SectionTitle('On Open Library'),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      header: true,
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _OwnedTile extends StatelessWidget {
  const _OwnedTile({
    required this.book,
    required this.onTap,
  });

  final Book book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final cover = book.coverPath;
    final lines = [
      book.title,
      // What tells two copies of one book apart.
      [
        bookTypeDetails(book.bookTypeId).$2,
        if ((book.pageCount ?? 0) > 0) '${book.pageCount} pages',
      ].join(' · '),
      [
        ?book.shelfName,
        if (book.editionPublisher?.isNotEmpty ?? false) book.editionPublisher!,
        if (book.editionYear != null) '${book.editionYear}',
      ].join(' · '),
    ];

    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              if (cover != null && cover.isNotEmpty) ...[
                BookCover(
                  path: cover,
                  shape: book.coverShape,
                  width: 40,
                  borderRadius: 4,
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lines.first,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    for (final line in lines.skip(1)) ...[
                      const SizedBox(height: 2),
                      Text(
                        line,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: small,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
