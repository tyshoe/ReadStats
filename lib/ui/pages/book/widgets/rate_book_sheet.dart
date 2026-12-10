import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/ui/pages/book/book_review_page.dart';
import 'package:read_stats/ui/pages/book/widgets/rating_favorite_row.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';

/// Rates [book]: stars (or a number) and the favorite heart, quickly, with
/// the way into writing a review. Waits until the reader is done — through
/// the review page too, if they go on to it.
///
/// Whatever was chosen is kept however the sheet closes: Done, a swipe down
/// or a tap outside. [justFinished] is for right after finishing the book,
/// and [again] for when that finish was a reread.
Future<void> showRateBookSheet({
  required BuildContext context,
  required Map<String, dynamic> book,
  required BookRepository bookRepository,
  required SettingsViewModel settingsViewModel,
  bool justFinished = false,
  bool again = false,
}) async {
  final draft = _Draft(
    rating: (book['rating'] as num?)?.toDouble(),
    favorite: book['is_favorite'] == 1,
  );
  final writeReview = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _RateBookSheet(
      book: book,
      draft: draft,
      justFinished: justFinished,
      again: again,
      useStars: settingsViewModel.defaultRatingStyleNotifier.value == 0,
    ),
  );

  final id = book['id'] as int;
  final source = justFinished ? 'finished' : 'book';
  final initialRating = (book['rating'] as num?)?.toDouble();
  if (draft.rating != initialRating) {
    await bookRepository.setRating(id, draft.rating);
    if (draft.rating != null) {
      AnalyticsService.instance.bookRated(source: source);
    }
  }
  if (draft.favorite != (book['is_favorite'] == 1)) {
    await bookRepository.toggleFavoriteStatus(id, draft.favorite);
  }

  if (writeReview == true && context.mounted) {
    await openBookReviewPage(
      context: context,
      book: {
        ...book,
        'rating': draft.rating,
        'is_favorite': draft.favorite ? 1 : 0,
      },
      bookRepository: bookRepository,
      settingsViewModel: settingsViewModel,
      source: source,
    );
  }
}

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
    final hasReview = (book['user_review'] as String? ?? '').trim().isNotEmpty;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: cs.onSurfaceVariant.withAlpha(80),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      switch ((widget.justFinished, widget.again)) {
                        (true, true) => 'Finished again!',
                        (true, false) => 'Finished!',
                        _ => 'Rate this book',
                      },
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.primaryColor,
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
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
              leading: Icon(FluentIcons.compose_16_filled, color: cs.primary),
              title: Text(hasReview ? 'Edit your review' : 'Write a review'),
              trailing: Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
              onTap: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
