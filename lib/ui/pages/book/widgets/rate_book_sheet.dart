import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/ui/pages/book/book_review_page.dart';
import 'package:read_stats/ui/pages/book/widgets/book_share_cards.dart';
import 'package:read_stats/ui/pages/book/widgets/rating_favorite_row.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/large_text.dart';

/// Rates [book]: stars (or a number) and the favorite heart, quickly, with
/// the way into writing a review. Waits until the reader is done — through
/// the review page too, if they go on to it.
///
/// Whatever was chosen is kept however the sheet closes: Done, a swipe down
/// or a tap outside. [justFinished] is for right after finishing the book,
/// and [again] for when that finish was a reread.
///
/// Just finished, the sheet is a short flow — rate, review, then share: the
/// review page comes back to the sheet, now showing the review, with Share
/// as its last step.
Future<void> showRateBookSheet({
  required BuildContext context,
  required Map<String, dynamic> book,
  required BookRepository bookRepository,
  required SettingsViewModel settingsViewModel,
  bool justFinished = false,
  bool again = false,
}) async {
  final id = book['id'] as int;
  final source = justFinished ? 'finished' : 'book';
  var current = book;
  // Callers pass the stored filename or the full path; the sheet's cover
  // needs the full one.
  final rawCover = book['cover_path'] as String?;
  if (rawCover != null && rawCover.isNotEmpty) {
    current = {
      ...book,
      'cover_path': await CoverService.resolveFullPath(rawCover),
    };
  }

  while (true) {
    if (!context.mounted) return;
    final draft = _Draft(
      rating: (current['rating'] as num?)?.toDouble(),
      favorite: current['is_favorite'] == 1,
    );
    final next = await showModalBottomSheet<_Next>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _RateBookSheet(
        book: current,
        draft: draft,
        justFinished: justFinished,
        again: again,
        useStars: settingsViewModel.defaultRatingStyleNotifier.value == 0,
      ),
    );

    final initialRating = (current['rating'] as num?)?.toDouble();
    if (draft.rating != initialRating) {
      await bookRepository.setRating(id, draft.rating);
      if (draft.rating != null) {
        AnalyticsService.instance.bookRated(source: source);
      }
    }
    if (draft.favorite != (current['is_favorite'] == 1)) {
      await bookRepository.toggleFavoriteStatus(id, draft.favorite);
    }

    if (!context.mounted) return;
    switch (next) {
      case _Next.review:
        await openBookReviewPage(
          context: context,
          book: {
            ...current,
            'rating': draft.rating,
            'is_favorite': draft.favorite ? 1 : 0,
          },
          bookRepository: bookRepository,
          settingsViewModel: settingsViewModel,
          source: source,
        );
        if (!justFinished || !context.mounted) return;
        // Back to the sheet for the share, with whatever the review page
        // saved — it edits the rating and heart too.
        final fresh = await bookRepository.getBookById(id);
        if (fresh == null || !context.mounted) return;
        current = {
          ...current,
          'rating': fresh['rating'],
          'is_favorite': fresh['is_favorite'],
          'user_review': fresh['user_review'],
        };
      case _Next.share:
        // After the rating is saved, so the cards show it.
        AnalyticsService.instance.finishShareOpened();
        await openBookShareById(context, id, source: source);
        return;
      case null:
        return;
    }
  }
}

/// Where the sheet leads once it closes, if anywhere.
enum _Next { review, share }

/// What the sheet has chosen so far, read once it closes.
class _Draft {
  double? rating;
  bool favorite;
  _Draft({required this.rating, required this.favorite});
}

class _RateBookSheet extends StatefulWidget {
  final Map<String, dynamic> book;
  final _Draft draft;
  final bool justFinished;
  final bool again;
  final bool useStars;

  const _RateBookSheet({
    required this.book,
    required this.draft,
    required this.justFinished,
    required this.again,
    required this.useStars,
  });

  @override
  State<_RateBookSheet> createState() => _RateBookSheetState();
}

class _RateBookSheetState extends State<_RateBookSheet> {
  late final _ratingText = TextEditingController(
    text: widget.draft.rating?.toStringAsFixed(2) ?? '',
  );

  @override
  void dispose() {
    _ratingText.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final book = widget.book;
    final cover = book['cover_path'] as String?;
    final author = (book['author'] as String?)?.trim();
    final review = (book['user_review'] as String? ?? '').trim();
    final finished = widget.justFinished;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurfaceVariant.withAlpha(80),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        switch ((finished, widget.again)) {
                          (true, true) => 'Finished again!',
                          (true, false) => 'Finished!',
                          _ => 'Rate this book',
                        },
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                  ),
                  // Just finished, Share below is the way out that matters;
                  // Done stands back.
                  if (finished)
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Done'),
                    )
                  else
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.accentFill,
                      ),
                      child: const Text('Done'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  if (cover != null && cover.isNotEmpty) ...[
                    BookCover(
                      path: cover,
                      semanticLabel: null,
                      shape: book['cover_shape'] as int?,
                      width: 56,
                      borderRadius: 6,
                    ),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          book['title'] as String? ?? '',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (author != null && author.isNotEmpty)
                          Text(
                            author,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                            maxLines: linesOf(context),
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (finished) ...[
              const SizedBox(height: 16),
              const Divider(height: 1),
            ],
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: RatingFavoriteRow(
                useStars: widget.useStars,
                rating: widget.draft.rating,
                ratingController: _ratingText,
                onRatingChanged: (r) => setState(() => widget.draft.rating = r),
                isFavorite: widget.draft.favorite,
                onFavoriteToggled: () => setState(
                  () => widget.draft.favorite = !widget.draft.favorite,
                ),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              leading: Icon(
                review.isEmpty
                    ? FluentIcons.compose_16_filled
                    : Icons.check_circle,
                color: cs.primary,
              ),
              title: Text(review.isEmpty ? 'Write a review' : 'Your review'),
              subtitle: review.isEmpty
                  ? null
                  : Text(
                      review,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
              trailing: review.isEmpty
                  ? Icon(Icons.chevron_right, color: cs.onSurfaceVariant)
                  : Text(
                      'Edit',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: cs.accentText,
                      ),
                    ),
              onTap: () => Navigator.pop(context, _Next.review),
            ),
            if (finished)
              // The last step: the moment a read is most worth showing,
              // offered where the reader already is.
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context, _Next.share),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(FluentIcons.share_16_filled, size: 18),
                  label: const Text('Share this read'),
                ),
              )
            else
              const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
