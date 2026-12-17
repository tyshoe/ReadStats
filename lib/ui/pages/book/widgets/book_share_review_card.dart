import 'package:flutter/material.dart';
import 'package:read_stats/ui/pages/book/widgets/book_share_data.dart';
import 'package:read_stats/ui/pages/book/widgets/book_share_parts.dart';
import 'package:read_stats/ui/pages/share/share_look.dart';
import 'package:read_stats/ui/pages/share/share_models.dart';
import 'package:read_stats/ui/pages/share/widgets/share_parts.dart';
import 'package:read_stats/ui/pages/share/widgets/share_stats_parts.dart';

/// What the reader made of it: the book and its rating, then their review on
/// a panel, the larger the shorter it is. With no review, the rating is what
/// the panel shows.
class BookReviewCard extends StatelessWidget {
  final BookShare data;
  final ShareEnv env;

  /// What of the review to show. Empty without one.
  final String passage;

  const BookReviewCard({
    super.key,
    required this.data,
    required this.env,
    required this.passage,
  });

  @override
  Widget build(BuildContext context) {
    final look = env.look;
    final dates = env.shows(ShareDetail.dates) ? data.dateRange : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BookShareHeader(
          book: data.book,
          look: look,
          rating: passage.isNotEmpty && env.shows(ShareDetail.rating),
          // A post is short: its room goes to the words.
          cover: env.format == ShareFormat.post
              ? const Size(88, 128)
              : const Size(108, 158),
        ),
        const SizedBox(height: 20),
        SharePanel(
          look: look,
          parts: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              // Turned off on another card, the rating still shows here if it
              // is all there is.
              child: passage.isEmpty ? _buildRating(look) : _buildReview(look),
            ),
            if (dates != null) BookShareDates(dates, look: look),
          ],
        ),
      ],
    );
  }

  Widget _buildRating(ShareLook look) {
    final rating = data.book.rating;
    return Column(
      children: [
        Text(
          rating.toStringAsFixed(1),
          style: const TextStyle(
            fontSize: 64,
            fontWeight: FontWeight.w900,
            letterSpacing: -2,
            height: 1.05,
          ),
        ),
        const SizedBox(height: 4),
        ShareStars(rating: rating, look: look, size: 42),
      ],
    );
  }

  Widget _buildReview(ShareLook look) {
    final (size, height) = switch (passage.length) {
      < 40 => (25.0, 1.3),
      < 90 => (21.0, 1.36),
      < 170 => (18.0, 1.42),
      _ => (16.0, 1.46),
    };
    // A story has the height for larger words.
    final larger = env.format == ShareFormat.story ? 2 : 0;
    return BookShareQuote(
      passage,
      look: look,
      style: TextStyle(
        fontSize: size + larger,
        fontWeight: FontWeight.w500,
        fontStyle: FontStyle.italic,
        height: height,
      ),
    );
  }
}
