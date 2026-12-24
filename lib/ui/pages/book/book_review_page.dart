import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/ui/pages/book/widgets/rating_favorite_row.dart';
import 'package:read_stats/ui/pages/book/widgets/review_book_header.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/field_decoration.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// Opens the review page for [book] and waits for it to close.
///
/// [source] is `finished` when it follows finishing the book, else `book`.
Future<void> openBookReviewPage({
  required BuildContext context,
  required Map<String, dynamic> book,
  required BookRepository bookRepository,
  required SettingsViewModel settingsViewModel,
  String source = 'book',
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      settings: FullWidthPage.settings,
      builder: (_) => BookReviewPage(
        book: book,
        bookRepository: bookRepository,
        settingsViewModel: settingsViewModel,
        source: source,
      ),
    ),
  );
}

/// Writing a review, with the whole screen to do it in: the book at the top
/// (cover, series, format, when it was read), then the rating and favorite
/// heart, the review, and Save at the bottom.
/// Nothing is written until Save; leaving with changes asks first.
class BookReviewPage extends StatefulWidget {
  final Map<String, dynamic> book;
  final BookRepository bookRepository;
  final SettingsViewModel settingsViewModel;
  final String source;

  const BookReviewPage({
    super.key,
    required this.book,
    required this.bookRepository,
    required this.settingsViewModel,
    this.source = 'book',
  });

  @override
  State<BookReviewPage> createState() => _BookReviewPageState();
}

class _BookReviewPageState extends State<BookReviewPage> {
  late final double? _initialRating = (widget.book['rating'] as num?)
      ?.toDouble();
  late final bool _initialFavorite = widget.book['is_favorite'] == 1;
  late final String _initialReview =
      (widget.book['user_review'] as String? ?? '').trim();

  late double? _rating = _initialRating;
  late bool _favorite = _initialFavorite;
  late final _review = TextEditingController(text: _initialReview);
  late final _ratingText = TextEditingController(
    text: _initialRating?.toStringAsFixed(2) ?? '',
  );
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('book_review');
    _review.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _review.dispose();
    _ratingText.dispose();
    super.dispose();
  }

  bool get _ratingChanged => _rating != _initialRating;
  bool get _favoriteChanged => _favorite != _initialFavorite;
  bool get _reviewChanged => _review.text.trim() != _initialReview;
  bool get _dirty => _ratingChanged || _favoriteChanged || _reviewChanged;

  Future<void> _save() async {
    setState(() => _saving = true);
    final id = widget.book['id'] as int;
    final repo = widget.bookRepository;
    if (_ratingChanged) {
      await repo.setRating(id, _rating);
      if (_rating != null) {
        AnalyticsService.instance.bookRated(source: widget.source);
      }
    }
    if (_favoriteChanged) await repo.toggleFavoriteStatus(id, _favorite);
    if (_reviewChanged) {
      await repo.setReview(id, _review.text);
      if (_review.text.trim().isNotEmpty) {
        AnalyticsService.instance.reviewWritten(source: widget.source);
      }
    }
    if (mounted) Navigator.pop(context);
  }

  Future<bool> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('Your review hasn\'t been saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Discard',
              style: TextStyle(color: Theme.of(ctx).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    return discard == true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = widget.settingsViewModel.accentColorNotifier.value;

    return PopScope(
      canPop: !_dirty || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: GutteredAppBar(
          child: AppBar(centerTitle: false, title: const Text('Review')),
        ),
        body: PageFrame(
          child: Column(
          children: [
            // Scrolls rather than stretching the box to fit, so the keyboard
            // moves the page up instead of squeezing the review.
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  ReviewBookHeader(
                    book: widget.book,
                    dateFormat: DateFormat(
                      widget.settingsViewModel.defaultDateFormatNotifier.value,
                    ),
                  ),
                  const SizedBox(height: 16),
                  RatingFavoriteRow(
                    useStars:
                        widget
                            .settingsViewModel
                            .defaultRatingStyleNotifier
                            .value ==
                        0,
                    rating: _rating,
                    ratingController: _ratingText,
                    onRatingChanged: (r) => setState(() => _rating = r),
                    isFavorite: _favorite,
                    onFavoriteToggled: () =>
                        setState(() => _favorite = !_favorite),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _review,
                    minLines: 8,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    decoration: filledFieldDecoration(
                      theme,
                    ).copyWith(hintText: 'What did you think?'),
                  ),
                ],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: _dirty && !_saving ? _save : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.accentFill,
                    disabledBackgroundColor: accent.withValues(alpha: 0.4),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('Save'),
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
