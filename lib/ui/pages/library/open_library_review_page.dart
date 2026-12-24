import 'package:flutter/material.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/open_library_update_service.dart';
import 'package:read_stats/domain/library_completeness.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// One book's part of the review: the book, what it was checked against,
/// and what Open Library would add to it.
typedef ReviewBook = ({
  BookCompleteness book,
  OpenLibraryUpdate update,
  List<DetailChange> changes,
});

/// What the review saved, for the page beneath to report.
typedef ReviewResult = ({int books, int details, int lostCovers});

/// Every detail Open Library has that the reader's books are missing, book
/// by book, to add in one go: Library health' "Review and add all".
///
/// Everything starts ticked, as on the update page's New section: each is
/// an addition, so taking it replaces nothing the reader entered. A book's
/// heading ticks or unticks all of its own. Saving goes book by book
/// through the same path as Update (which also links each book to the
/// edition it was checked against), and the page can't be left until it's
/// done, so nothing is half-saved by backing out.
class OpenLibraryReviewPage extends StatefulWidget {
  final List<ReviewBook> books;

  const OpenLibraryReviewPage({super.key, required this.books});

  @override
  State<OpenLibraryReviewPage> createState() => _OpenLibraryReviewPageState();
}

class _OpenLibraryReviewPageState extends State<OpenLibraryReviewPage> {
  late final Set<DetailChange> _chosen = {
    for (final b in widget.books) ...b.changes,
  };

  /// While saving, how many books are done.
  int? _saved;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('open_library_review');
  }

  void _toggleBook(ReviewBook b) {
    setState(() {
      if (b.changes.every(_chosen.contains)) {
        _chosen.removeAll(b.changes);
      } else {
        _chosen.addAll(b.changes);
      }
    });
  }

  Future<void> _save() async {
    final todo = [
      for (final b in widget.books)
        (
          b,
          [
            for (final c in b.changes)
              if (_chosen.contains(c)) c,
          ],
        ),
    ].where((e) => e.$2.isNotEmpty).toList();
    setState(() => _saved = 0);
    var books = 0, details = 0, lostCovers = 0;
    for (final (b, chosen) in todo) {
      final saved = await b.update.apply(b.book.id, chosen);
      if (saved > 0) books++;
      details += saved;
      lostCovers += chosen.length - saved;
      if (!mounted) return;
      setState(() => _saved = _saved! + 1);
    }
    AnalyticsService.instance.openLibraryUpdated(
      source: 'review_all',
      changes: details,
    );
    if (!mounted) return;
    Navigator.pop<ReviewResult>(context, (
      books: books,
      details: details,
      lostCovers: lostCovers,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final n = _chosen.length;
    final nBooks = widget.books
        .where((b) => b.changes.any(_chosen.contains))
        .length;
    final saving = _saved != null;

    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: GutteredAppBar(
          child: AppBar(
            centerTitle: false,
            title: const Text('Add from Open Library'),
          ),
        ),
        body: PageFrame(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Text(
                        "Everything here is missing from your books, so "
                        "nothing you've entered is replaced. Untick what you "
                        "don't want.",
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    ),
                    for (final b in widget.books)
                      _BookReview(
                        review: b,
                        chosen: _chosen,
                        enabled: !saving,
                        onToggleBook: () => _toggleBook(b),
                        onToggle: (c) => setState(() {
                          if (!_chosen.remove(c)) _chosen.add(c);
                        }),
                      ),
                  ],
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: saving
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            LinearProgressIndicator(
                              value: nBooks == 0 ? null : _saved! / nBooks,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Adding details… ${_saved!} of $nBooks books',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: muted,
                              ),
                            ),
                          ],
                        )
                      : FilledButton(
                          onPressed: n == 0 ? null : _save,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                          child: Text(
                            n == 0
                                ? 'Nothing chosen'
                                : 'Add $n ${n == 1 ? 'detail' : 'details'} '
                                      'to $nBooks '
                                      '${nBooks == 1 ? 'book' : 'books'}',
                          ),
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

/// One book: its cover, title and a tick for all of it, then each detail
/// with its own tick.
class _BookReview extends StatelessWidget {
  final ReviewBook review;
  final Set<DetailChange> chosen;
  final bool enabled;
  final VoidCallback onToggleBook;
  final ValueChanged<DetailChange> onToggle;

  const _BookReview({
    required this.review,
    required this.chosen,
    required this.enabled,
    required this.onToggleBook,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = cs.onSurfaceVariant;
    final row = review.book.book;
    final cover = row['cover_path'] as String?;
    final all = review.changes.every(chosen.contains);
    final some = review.changes.any(chosen.contains);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Material(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── The book ────────────────────────────────────────────────
            Semantics(
              checked: all,
              mixed: some && !all,
              child: InkWell(
                onTap: enabled ? onToggleBook : null,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  child: Row(
                    children: [
                      if (cover != null && cover.isNotEmpty) ...[
                        BookCover(
                          path: cover,
                          semanticLabel: null,
                          shape: row['cover_shape'] as int?,
                          width: 32,
                          borderRadius: 4,
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row['title'] as String? ?? '',
                              maxLines: linesOf(context),
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${review.changes.length} '
                              '${review.changes.length == 1 ? 'detail' : 'details'}'
                              ' to add',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        all
                            ? Icons.check_box
                            : some
                            ? Icons.indeterminate_check_box
                            : Icons.check_box_outline_blank,
                        color: some ? cs.primary : muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1, indent: 12, endIndent: 12),

            // ── Its details ─────────────────────────────────────────────
            for (final change in review.changes)
              _DetailLine(
                change: change,
                chosen: chosen.contains(change),
                onTap: enabled ? () => onToggle(change) : null,
              ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  final DetailChange change;
  final bool chosen;
  final VoidCallback? onTap;

  const _DetailLine({
    required this.change,
    required this.chosen,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = cs.onSurfaceVariant;
    final isCover = change.detail == BookDetail.cover;
    final long = change.detail == BookDetail.description;
    return Semantics(
      checked: chosen,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 108,
                child: Text(
                  change.label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: chosen ? null : muted,
                  ),
                ),
              ),
              Expanded(
                child: isCover
                    ? Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Opacity(
                          opacity: chosen ? 1 : 0.4,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: Image.network(
                              change.value as String,
                              excludeFromSemantics: true,
                              width: 48,
                              height: 72,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  Icon(Icons.broken_image, color: muted),
                            ),
                          ),
                        ),
                      )
                    : Text(
                        change.proposed,
                        maxLines: long ? 3 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: chosen ? null : muted,
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              Icon(
                chosen ? Icons.check_box : Icons.check_box_outline_blank,
                color: chosen ? cs.primary : muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
