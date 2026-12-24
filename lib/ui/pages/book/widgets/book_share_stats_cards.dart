import 'dart:io';

import 'package:flutter/material.dart';
import 'package:read_stats/ui/pages/book/widgets/book_share_data.dart';
import 'package:read_stats/ui/pages/book/widgets/book_share_parts.dart';
import 'package:read_stats/ui/pages/share/share_look.dart';
import 'package:read_stats/ui/pages/share/share_models.dart';
import 'package:read_stats/ui/pages/share/widgets/share_parts.dart';
import 'package:read_stats/ui/pages/share/widgets/share_stats_parts.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';

/// Everything about the read on one card: the book and its rating, then a
/// panel led by the time it took, with the sessions, days and dates in words
/// under it, and the pace in smaller figures at the foot.
class BookStatsCard extends StatelessWidget {
  final BookShare data;
  final ShareEnv env;

  const BookStatsCard({super.key, required this.data, required this.env});

  @override
  Widget build(BuildContext context) {
    final look = env.look;
    final pace = env.shows(ShareDetail.pace)
        ? data.pace
        : const <ShareFigure>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BookShareHeader(
          book: data.book,
          look: look,
          rating: env.shows(ShareDetail.rating),
          info: env.shows(ShareDetail.info) ? data.info : const [],
        ),
        const SizedBox(height: 20),
        SharePanel(
          look: look,
          parts: [
            _buildHeadline(look),
            if (pace.isNotEmpty) ShareFigureRow(figures: pace, look: look),
          ],
        ),
      ],
    );
  }

  Widget _buildHeadline(ShareLook look) {
    final (:value, :rest) = data.headline!;
    final dates = env.shows(ShareDetail.dates) ? data.dateRange : null;
    return ShareHeadline(value: value, rest: rest, note: dates, look: look);
  }
}

/// The cover filling the frame, fading at the foot into the background color
/// the text is set on. Paints its whole frame itself.
class BookPosterCard extends StatelessWidget {
  final BookShare data;
  final ShareEnv env;

  const BookPosterCard({super.key, required this.data, required this.env});

  /// Under the text on a story: lower than other cards sit, to leave more of
  /// the cover clear, but still off the very edge.
  static const double _storyFoot = 56;

  @override
  Widget build(BuildContext context) {
    final frame = env.format.size;
    final look = env.look;
    final book = data.book;
    // With the cover itself on show, the blurred one's color goes near black:
    // half-dark, it is a brown as often as not.
    final base = look.blur == null
        ? look.base
        : Color.lerp(look.base, Colors.black, 0.75)!;
    final sticker = env.format.isSticker;

    // Where the frame is taller than the cover, filling it would cut off the
    // sides: the cover keeps its whole width and melts into the color under
    // it instead.
    final whole = book.aspect > frame.aspectRatio;
    final artHeight = whole ? frame.width / book.aspect : frame.height;

    final poster = Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: base)),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: artHeight,
          child: CoverSemantics(
            label: env.shows(ShareDetail.posterTitle) ? null : book.title,
            child: Image.file(
              File(book.coverPath!),
              fit: BoxFit.cover,
              // What is cut comes off the foot, under the text.
              alignment: Alignment.topCenter,
              filterQuality: FilterQuality.medium,
              cacheWidth: (frame.width * MediaQuery.devicePixelRatioOf(context))
                  .round(),
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
        if (whole)
          Positioned(
            left: 0,
            right: 0,
            top: artHeight * 0.7,
            // Past the edge of the art, so no line of it is left showing.
            height: artHeight * 0.3 + 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [base.withValues(alpha: 0), base],
                ),
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(
              sticker ? 22 : 26,
              76,
              sticker ? 22 : 26,
              switch (env.format) {
                ShareFormat.sticker => 18,
                ShareFormat.story => _storyFoot,
                ShareFormat.post => env.format.padding.bottom,
              },
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  base.withValues(alpha: 0),
                  base.withValues(alpha: 0.94),
                  base,
                  base,
                ],
                // Solid behind the text, so the cover's own lettering doesn't
                // show through it.
                stops: const [0, 0.22, 0.34, 1],
              ),
            ),
            child: _buildText(look),
          ),
        ),
      ],
    );

    return DefaultTextStyle.merge(
      // Set on the poster, not on whatever photo a sticker lands on.
      style: const TextStyle(shadows: []),
      child: sticker
          ? ClipRRect(borderRadius: BorderRadius.circular(24), child: poster)
          : poster,
    );
  }

  Widget _buildText(ShareLook look) {
    final book = data.book;
    final line = data.figureLine;
    final dates = env.shows(ShareDetail.dates) ? data.dateRange : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (env.shows(ShareDetail.posterTitle)) ...[
          Text(
            book.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              height: 1.16,
            ),
          ),
          if (book.author.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                book.author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: look.muted,
                ),
              ),
            ),
          const SizedBox(height: 8),
        ],
        if (book.rating > 0 && env.shows(ShareDetail.rating)) ...[
          ShareScore(rating: book.rating, look: look, size: 26),
          const SizedBox(height: 8),
        ],
        if (line.isNotEmpty && env.shows(ShareDetail.numbers)) ...[
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              line,
              maxLines: 1,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: Text(
                dates ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: look.muted,
                ),
              ),
            ),
            const SizedBox(width: 8),
            ShareBrand(look: look),
          ],
        ),
      ],
    );
  }
}
