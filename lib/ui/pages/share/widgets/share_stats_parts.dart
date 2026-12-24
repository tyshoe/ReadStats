import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:read_stats/ui/pages/share/share_look.dart';
import 'package:read_stats/ui/pages/share/widgets/share_parts.dart';
import 'package:read_stats/ui/widgets/chart_semantics.dart';

// What cards about reading are built from, whether it is a book's or a
// month's: the figures, their panel, the days as bars.

/// The book's title over its author, centered.
class ShareTitleBlock extends StatelessWidget {
  final ShareBook book;
  final ShareLook look;

  const ShareTitleBlock({super.key, required this.book, required this.look});

  static const double _size = 21;

  static bool _wraps(ShareBook book) => book.title.length > 27;

  /// What it takes of the card's height, so the cover can have the rest.
  static double heightOf(ShareBook book) =>
      (_wraps(book) ? 2 : 1) * _size * 1.18 + (book.author.isEmpty ? 0 : 22);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          book.title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: _size,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            height: 1.18,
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
                height: 1.3,
                fontWeight: FontWeight.w500,
                color: look.muted,
              ),
            ),
          ),
      ],
    );
  }
}

/// "4.5 ★★★★½", the figure first.
class ShareScore extends StatelessWidget {
  final double rating;
  final ShareLook look;
  final double size;

  const ShareScore({
    super.key,
    required this.rating,
    required this.look,
    this.size = 23,
  });

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            rating.toStringAsFixed(1),
            style: TextStyle(
              fontSize: size * 0.87,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
          SizedBox(width: size * 0.3),
          ShareStars(rating: rating, look: look, size: size),
        ],
      ),
    );
  }
}

/// [parts] on a panel that lifts them off the background, a rule between
/// each.
class SharePanel extends StatelessWidget {
  final ShareLook look;
  final List<Widget> parts;

  const SharePanel({super.key, required this.look, required this.parts});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: look.panel,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, part) in parts.indexed) ...[
            if (i > 0)
              Container(
                height: 1,
                margin: const EdgeInsets.symmetric(vertical: 13),
                color: look.faint,
              ),
            part,
          ],
        ],
      ),
    );
  }
}

/// The one figure a card leads with, large, and what it means under it.
class ShareHeadline extends StatelessWidget {
  final String value;
  final String? rest;

  /// A quieter last line.
  final String? note;

  final ShareLook look;

  const ShareHeadline({
    super.key,
    required this.value,
    required this.look,
    this.rest,
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    final rest = this.rest, note = this.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 52,
              fontWeight: FontWeight.w900,
              letterSpacing: -2,
              height: 1.05,
            ),
          ),
        ),
        if (rest != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              rest,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: look.muted,
              ),
            ),
          ),
      ],
    );
  }
}

/// The smaller figures under a [ShareHeadline], up to three.
class ShareFigureRow extends StatelessWidget {
  final List<ShareFigure> figures;
  final ShareLook look;

  const ShareFigureRow({super.key, required this.figures, required this.look});

  @override
  Widget build(BuildContext context) {
    return Row(
      // Three reach from edge to edge; fewer keep together at the start.
      mainAxisAlignment: figures.length > 2
          ? MainAxisAlignment.spaceBetween
          : MainAxisAlignment.start,
      spacing: figures.length > 2 ? 0 : 36,
      children: [
        for (final f in figures)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                f.value,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  height: 1.2,
                ),
              ),
              Text(
                f.label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: look.muted,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Reading day by day: a bar for each, a dot for a day off, and nothing for
/// one still to come (null).
class ShareDayBars extends StatelessWidget {
  final List<int?> bars;
  final ShareLook look;
  final double height;

  /// The days in words, for screen readers.
  final String semanticLabel;

  const ShareDayBars({
    super.key,
    required this.semanticLabel,
    required this.bars,
    required this.look,
    required this.height,
  });

  @override
  Widget build(BuildContext context) => ChartSemantics(
    label: semanticLabel,
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _DayBarsPainter(
          bars: bars,
          color: look.highlight,
          empty: look.faint,
        ),
      ),
    ),
  );
}

class _DayBarsPainter extends CustomPainter {
  final List<int?> bars;
  final Color color;
  final Color empty;

  _DayBarsPainter({
    required this.bars,
    required this.color,
    required this.empty,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final most = bars.nonNulls.fold(1, math.max);
    final pitch = size.width / bars.length;
    // A short read gets wide bars, not a few thin ones lost in the frame.
    final width = math.min(pitch * 0.68, 26.0);
    for (final (i, v) in bars.indexed) {
      if (v == null) continue;
      final x = pitch * i + (pitch - width) / 2;
      // A day off is a dot on the line.
      final h = v == 0
          ? math.min(width, 4.0)
          : math.max(width, size.height * v / most);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, size.height - h, width, h),
          Radius.circular(math.min(width / 2, 6)),
        ),
        Paint()..color = v == 0 ? empty : color,
      );
    }
  }

  @override
  bool shouldRepaint(_DayBarsPainter old) =>
      old.bars != bars || old.color != color || old.empty != empty;
}
