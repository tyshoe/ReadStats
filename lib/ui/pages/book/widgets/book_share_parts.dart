import 'package:flutter/material.dart';
import 'package:read_stats/ui/pages/share/share_look.dart';
import 'package:read_stats/ui/pages/share/widgets/share_parts.dart';
import 'package:read_stats/ui/pages/share/widgets/share_stats_parts.dart';

/// The top of a card about the read: the cover, with the title, author and
/// rating beside it, then any [info] about the book in small lines.
class BookShareHeader extends StatelessWidget {
  final ShareBook book;
  final ShareLook look;
  final bool rating;
  final List<String> info;
  final Size cover;

  const BookShareHeader({
    super.key,
    required this.book,
    required this.look,
    required this.rating,
    this.info = const [],
    this.cover = const Size(108, 158),
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Without art, the title beside it would only be said twice.
        if (book.hasCover) ...[
          ShareCover(
            book: book,
            semanticLabel: null,
            maxWidth: cover.width,
            maxHeight: cover.height,
          ),
          const SizedBox(width: 18),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                book.title,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: book.hasCover ? 20 : 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  height: 1.18,
                ),
              ),
              if (book.author.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    book.author,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: look.muted,
                    ),
                  ),
                ),
              if (rating && book.rating > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 9),
                  child: ShareScore(rating: book.rating, look: look),
                ),
              if (info.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 9),
                  child: Text(
                    info.join('\n'),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                      color: look.muted,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// When it was read, at the foot of a [SharePanel].
class BookShareDates extends StatelessWidget {
  final String dates;
  final ShareLook look;

  const BookShareDates(this.dates, {super.key, required this.look});

  @override
  Widget build(BuildContext context) {
    return Text(
      dates,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: look.muted,
      ),
    );
  }
}

/// The reader's words. The bar says it's a quote, so no marks are needed.
class BookShareQuote extends StatelessWidget {
  final String text;
  final ShareLook look;
  final TextStyle style;

  const BookShareQuote(
    this.text, {
    super.key,
    required this.look,
    required this.style,
  });

  static const double _bar = 3;
  static const double _gap = 12;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: _bar,
            decoration: BoxDecoration(
              color: look.star,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: _gap),
          Expanded(child: Text(text, style: style)),
        ],
      ),
    );
  }
}
