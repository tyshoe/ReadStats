import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:read_stats/domain/badges.dart';
import 'package:read_stats/domain/year_wrapped.dart';
import 'package:read_stats/ui/pages/wrapped/slides/wrapped_slide_view.dart';
import 'package:read_stats/ui/pages/wrapped/wrapped_style.dart';

// ── The big ones ─────────────────────────────────────────────────────────────

/// The year's biggest books, top five: by pages for print and ebooks, or —
/// with [byTime] — by the time spent with them this year, whatever the
/// format. Each its own slide, shown when it has two books to compare. Every
/// book carries a tag for its format, so a listen reads as one without
/// relying on a square cover.
class BigBooksSlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;
  final bool byTime;

  const BigBooksSlide({
    super.key,
    required this.env,
    required this.palette,
    this.byTime = false,
  });

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) => _build(context, box.maxHeight));

  // Roughly what the slide takes, for fitting it to a short screen: the
  // heading and hero, then each rank row.
  static const _baseHeight = 360.0;
  static const _rowHeight = 48.0;

  /// [room] is the height the slide has. On a short screen the ranking loses
  /// rows from the bottom, down to #2, so nothing runs off the foot.
  Widget _build(BuildContext context, double room) {
    final w = env.w;
    final a = env.entrance;
    final ranked = byTime ? w.booksByTime : w.booksByLength;
    final hero = ranked.first;
    int measure(WrappedBook b) => byTime ? b.minutes : b.pages;
    String format(int v) =>
        byTime ? YearWrapped.formatMinutes(v) : YearWrapped.plural(v, 'page');

    var rows = math.min(4, ranked.length - 1);
    while (rows > 1 && _baseHeight + rows * _rowHeight > room) {
      rows--;
    }
    final next = ranked.skip(1).take(rows).toList();

    // How the hero measures against the year's typical book, when it
    // clearly outsizes it.
    String? scale;
    if (ranked.length >= 3) {
      final average = ranked.fold(0, (s, b) => s + measure(b)) / ranked.length;
      final ratio = measure(hero) / average;
      if (ratio >= 1.5) {
        scale = '${ratio.toStringAsFixed(1)}× your average book';
      }
    }

    // A countdown, as on Top books: the runners-up fill in from the bottom,
    // then the biggest lands above them.
    const step = 0.08;
    double rowAt(int i) => 0.1 + (next.length - 1 - i) * step;
    final heroAt = next.isEmpty ? 0.1 : 0.1 + next.length * step + 0.06;
    double after(double delay) => math.min(heroAt + delay, 0.8);

    return SlideBody(
      children: [
        SlideEyebrow(byTime ? 'Most time' : 'The big ones', entrance: a),
        const SizedBox(height: 14),
        Reveal(
          animation: a,
          start: 0.02,
          end: 0.4,
          child: Text(
            byTime
                ? 'The book you\nspent longest with.'
                : 'Your biggest\nread.',
            style: WrappedType.headline(context, size: 30),
          ),
        ),
        const SlideGap(28),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Reveal(
              animation: a,
              start: heroAt,
              end: math.min(heroAt + 0.35, 1),
              lift: 48,
              child: Transform.rotate(
                angle: -0.05,
                child: WrappedCover(
                  book: hero,
                  semanticLabel: null,
                  width: 104,
                  palette: palette,
                ),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: CountUp(
                      animation: a,
                      value: measure(hero),
                      format: byTime
                          ? YearWrapped.formatMinutes
                          : YearWrapped.formatNumber,
                      start: after(0.05),
                      end: math.min(after(0.05) + 0.45, 1),
                      style: WrappedType.hero(
                        context,
                        size: 52,
                        color: palette.accent,
                      ),
                    ),
                  ),
                  Reveal(
                    animation: a,
                    start: after(0.08),
                    end: math.min(after(0.08) + 0.25, 1),
                    child: Text(
                      byTime ? 'spent with it this year' : 'pages',
                      style: WrappedType.body(context),
                    ),
                  ),
                  if (scale != null) ...[
                    const SizedBox(height: 6),
                    Reveal(
                      animation: a,
                      start: after(0.3),
                      end: math.min(after(0.3) + 0.2, 1),
                      child: Text(
                        scale,
                        style: WrappedType.caption(context, alpha: 0.95)
                            .copyWith(
                              fontWeight: FontWeight.w700,
                              color: palette.accent,
                            ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Reveal(
                    animation: a,
                    start: after(0.14),
                    end: math.min(after(0.14) + 0.25, 1),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _FormatTag(format: hero.format),
                        const SizedBox(height: 6),
                        _TitleBlock(book: hero),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (next.isNotEmpty) ...[
          const SlideGap(26),
          Reveal(
            animation: a,
            start: 0.06,
            end: 0.3,
            lift: 8,
            child: Text(
              byTime ? 'NEXT MOST TIME' : 'NEXT BIGGEST',
              style: WrappedType.eyebrow(context).copyWith(fontSize: 10),
            ),
          ),
          const SizedBox(height: 10),
          for (final (i, b) in next.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Reveal(
                animation: a,
                start: rowAt(i),
                end: rowAt(i) + 0.2,
                child: _RankRow(
                  book: b,
                  rank: i + 2,
                  value: format(measure(b)),
                  fraction: measure(b) / measure(hero),
                  animation: a,
                  barStart: rowAt(i) + 0.03,
                  palette: palette,
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// The book's format in a word and an icon: Audiobook, Print or Ebook.
/// [compact] gives the icon alone, for a rank row.
class _FormatTag extends StatelessWidget {
  final WrappedFormat format;
  final bool compact;

  const _FormatTag({required this.format, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final (IconData icon, String label) = switch (format) {
      WrappedFormat.audio => (Icons.headphones, 'Audiobook'),
      WrappedFormat.ebook => (Icons.tablet_android, 'Ebook'),
      WrappedFormat.physical => (Icons.menu_book, 'Print'),
    };
    final color = Colors.white.withValues(alpha: 0.85);
    if (compact) {
      return Tooltip(
        message: label,
        child: Icon(icon, size: 14, color: color),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: WrappedType.caption(
              context,
              alpha: 0.9,
            ).copyWith(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// One of the next-biggest books under the hero: its place, a small cover,
/// the title and its format over a bar sized against the hero, and the
/// figure.
class _RankRow extends StatelessWidget {
  final WrappedBook book;
  final int rank;
  final String value;

  /// Against the hero: 1 is as big as it.
  final double fraction;
  final Animation<double> animation;

  /// When in the entrance the bar starts to grow.
  final double barStart;
  final WrappedPalette palette;

  const _RankRow({
    required this.book,
    required this.rank,
    required this.value,
    required this.fraction,
    required this.animation,
    required this.barStart,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final grow = CurvedAnimation(
      parent: animation,
      curve: Interval(
        barStart,
        (barStart + 0.35).clamp(0, 1),
        curve: Curves.easeOutCubic,
      ),
    );
    return Row(
      children: [
        SizedBox(
          width: 18,
          child: Text(
            '$rank',
            style: WrappedType.title(
              context,
              size: 15,
            ).copyWith(color: Colors.white.withValues(alpha: 0.85)),
          ),
        ),
        WrappedCover(
          book: book,
          semanticLabel: null,
          width: 26,
          palette: palette,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WrappedType.title(context, size: 15),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _FormatTag(format: book.format, compact: true),
                  const SizedBox(width: 6),
                  Text(
                    value,
                    style: WrappedType.caption(
                      context,
                      alpha: 0.9,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 6,
                  child: ColoredBox(
                    color: Colors.white.withValues(alpha: 0.12),
                    child: AnimatedBuilder(
                      animation: grow,
                      builder: (context, _) => FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: (fraction * grow.value).clamp(0.0, 1.0),
                        child: ColoredBox(
                          color: palette.accent.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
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

class _TitleBlock extends StatelessWidget {
  final WrappedBook book;
  final TextAlign align;

  const _TitleBlock({required this.book, this.align = TextAlign.start});

  @override
  Widget build(BuildContext context) {
    final cross = align == TextAlign.center
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start;
    return Column(
      crossAxisAlignment: cross,
      children: [
        Text(
          book.title,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: WrappedType.title(context),
        ),
        if (book.author.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            book.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: align,
            style: WrappedType.caption(context, alpha: 0.75),
          ),
        ],
      ],
    );
  }
}

// ── Top books ────────────────────────────────────────────────────────────────

/// The reader's own top books of the year: their #1 as the hero and the rest
/// of their top five under it, from Profile → Top books.
///
/// Wrapped doesn't rank for them. Without a ranking it names a book only
/// when nothing else could be the pick (see YearWrapped.bookOfTheYear), and
/// otherwise asks: the likeliest contenders and a button to rank the year,
/// which comes back to the slide filled in.
class TopBooksSlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;

  const TopBooksSlide({super.key, required this.env, required this.palette});

  @override
  Widget build(BuildContext context) {
    final w = env.w;
    final pick = w.bookOfTheYear;
    final List<WrappedBook> ranked;
    final _TopKind kind;
    if (pick case (final book, BookOfYearReason.chosen)) {
      // The reader's list, #1 first. A pick made before the lists existed
      // stands alone.
      ranked = w.topRanked.isNotEmpty && w.topRanked.first.id == book.id
          ? w.topRanked
          : [book];
      kind = _TopKind.ranked;
    } else if (w.ratedBooks.isNotEmpty) {
      // Not ranked yet: the highest rated stand in, as on the summary card,
      // with a nudge to rank them properly.
      ranked = w.highestRated;
      kind = _TopKind.highestRated;
    } else if (pick case (final book, _)) {
      ranked = [book];
      kind = pick.$2 == BookOfYearReason.onlyBook
          ? _TopKind.onlyBook
          : _TopKind.favorite;
    } else {
      return _AskSlide(env: env, palette: palette);
    }
    return LayoutBuilder(
      builder: (context, box) => _ranked(context, ranked, kind, box.maxHeight),
    );
  }

  // Roughly what the slide takes, for fitting it to a short screen: the
  // heading and hero, then each row under it.
  static const _baseHeight = 400.0;
  static const _rowHeight = 54.0;

  Widget _ranked(
    BuildContext context,
    List<WrappedBook> ranked,
    _TopKind kind,
    double room,
  ) {
    final w = env.w;
    final a = env.entrance;
    final hero = ranked.first;
    final ownList = kind == _TopKind.ranked;
    final onRank = env.onRankBooks;
    // Highest rated is only a stand-in: ask for the real list under it.
    final nudge = kind == _TopKind.highestRated && onRank != null;

    var rows = math.min(4, ranked.length - 1);
    final base = _baseHeight + (nudge ? 56 : 0);
    while (rows > 1 && base + 30 + rows * _rowHeight > room) {
      rows--;
    }
    final next = ranked.skip(1).take(rows).toList();

    // Why a book Wrapped named itself is the one. A ranked or highest-rated
    // list says it in its heading.
    final reasonText = switch (kind) {
      _TopKind.favorite => 'Your one favourite of ${w.year}',
      _TopKind.onlyBook => 'The one you finished this year',
      _ => null,
    };

    // A countdown: the list fills in from the bottom — #5, #4, #3, #2 —
    // then a held beat, and the #1 lands slowly, cover, halo and all.
    const step = 0.09;
    double rowAt(int i) => 0.05 + (next.length - 1 - i) * step;
    final heroAt = next.isEmpty ? 0.05 : 0.05 + next.length * step + 0.06;
    double after(double delay) => math.min(heroAt + delay, 0.85);
    double until(double start) => math.min(start + 0.2, 1);

    final scale = CurvedAnimation(
      parent: a,
      curve: Interval(
        heroAt,
        math.min(heroAt + 0.42, 1),
        curve: Curves.easeOutBack,
      ),
    );
    final glow = CurvedAnimation(
      parent: a,
      curve: Interval(
        heroAt,
        math.min(heroAt + 0.5, 1),
        curve: Curves.easeOutCubic,
      ),
    );

    return SlideBody(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Row(
          children: [
            Expanded(
              child: SlideEyebrow(
                switch (kind) {
                  _TopKind.ranked => 'Your top books',
                  _TopKind.highestRated => 'Highest rated',
                  _ => 'Book of the year',
                },
                entrance: a,
              ),
            ),
            if (onRank != null && !nudge)
              Reveal(
                animation: a,
                start: after(0.4),
                end: 1,
                child: _EditChip(
                  label: ownList ? 'Edit' : 'Rank',
                  onTap: onRank,
                ),
              ),
          ],
        ),
        const SlideGap(12),
        Stack(
          alignment: Alignment.center,
          children: [
            // A halo behind the cover, in the slide's accent, blooming
            // out as the #1 lands.
            AnimatedBuilder(
              animation: glow,
              builder: (context, child) => Opacity(
                opacity: glow.value,
                child: Transform.scale(
                  scale: 0.4 + 0.6 * glow.value,
                  child: child,
                ),
              ),
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      palette.accent.withValues(alpha: 0.45),
                      palette.accent.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: scale,
              builder: (context, child) => Opacity(
                opacity: scale.value.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 0.5 + 0.5 * scale.value,
                  child: child,
                ),
              ),
              child: WrappedCover(
                book: hero,
                semanticLabel: null,
                width: 128,
                palette: palette,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (ownList || kind == _TopKind.highestRated) ...[
          Reveal(
            animation: a,
            start: after(0.22),
            end: until(after(0.22)),
            child: _Medal(rank: 1, size: 18),
          ),
          const SizedBox(height: 6),
        ],
        Reveal(
          animation: a,
          start: after(0.27),
          end: until(after(0.27)),
          child: _TitleBlock(book: hero, align: TextAlign.center),
        ),
        if (hero.isRated) ...[
          const SizedBox(height: 10),
          Reveal(
            animation: a,
            start: after(0.32),
            end: until(after(0.32)),
            child: WrappedStars(rating: hero.rating, size: 20),
          ),
        ],
        if (reasonText != null) ...[
          const SizedBox(height: 12),
          Reveal(
            animation: a,
            start: after(0.36),
            end: until(after(0.36)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                reasonText,
                textAlign: TextAlign.center,
                style: WrappedType.caption(
                  context,
                  alpha: 0.95,
                ).copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
        if (next.isNotEmpty) ...[
          const SlideGap(30),
          for (final (i, b) in next.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Reveal(
                animation: a,
                start: rowAt(i),
                end: until(rowAt(i)),
                child: _TopRow(book: b, rank: i + 2, palette: palette),
              ),
            ),
        ],
        if (nudge) ...[
          const SlideGap(18),
          Reveal(
            animation: a,
            start: after(0.4),
            end: 1,
            child: TextButton.icon(
              onPressed: onRank,
              icon: const Icon(Icons.format_list_numbered, size: 18),
              label: const Text('Rank your top 5'),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// What the Top books slide is showing.
enum _TopKind { ranked, highestRated, favorite, onlyBook }

/// A rank in its medal's colour — gold, silver, bronze — and a plain number
/// past the podium, as the Top books card marks them.
class _Medal extends StatelessWidget {
  final int rank;
  final double size;

  const _Medal({required this.rank, this.size = 16});

  static final _colors = [
    badgeTierColor(BadgeTier.gold),
    badgeTierColor(BadgeTier.silver),
    badgeTierColor(BadgeTier.bronze),
  ];

  @override
  Widget build(BuildContext context) {
    final color = rank <= 3
        ? _colors[rank - 1]
        : Colors.white.withValues(alpha: 0.85);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (rank <= 3) ...[
          Icon(Icons.workspace_premium, size: size, color: color),
          const SizedBox(width: 2),
        ],
        Text(
          '#$rank',
          style: WrappedType.caption(
            context,
            alpha: 0.95,
          ).copyWith(fontWeight: FontWeight.w800, color: color),
        ),
      ],
    );
  }
}

/// One of #2–#5 under the hero: medal, small cover, title and author, stars.
class _TopRow extends StatelessWidget {
  final WrappedBook book;
  final int rank;
  final WrappedPalette palette;

  const _TopRow({
    required this.book,
    required this.rank,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 46, child: _Medal(rank: rank)),
        WrappedCover(
          book: book,
          semanticLabel: null,
          width: 30,
          palette: palette,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                book.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WrappedType.title(context, size: 15),
              ),
              if (book.author.isNotEmpty)
                Text(
                  book.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WrappedType.caption(context),
                ),
            ],
          ),
        ),
        if (book.isRated) ...[
          const SizedBox(width: 10),
          WrappedStars(rating: book.rating, size: 12),
        ],
      ],
    );
  }
}

/// No pick to make for the reader, so the slide asks: the likeliest
/// contenders — favourites and the highest rated, else the latest finished —
/// and a button to rank the year.
class _AskSlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;

  const _AskSlide({required this.env, required this.palette});

  static const _maxCovers = 8;

  @override
  Widget build(BuildContext context) {
    final w = env.w;
    final a = env.entrance;
    final contenders = w.topContenders;
    final books = (contenders.isNotEmpty ? contenders : w.finished.reversed)
        .take(_maxCovers)
        .toList();

    return SlideBody(
      children: [
        SlideEyebrow('Your top books', entrance: a),
        const SizedBox(height: 14),
        Reveal(
          animation: a,
          start: 0.02,
          end: 0.4,
          child: Text(
            'Which ones were\nyour best?',
            style: WrappedType.headline(context, size: 34),
          ),
        ),
        const SizedBox(height: 12),
        Reveal(
          animation: a,
          start: 0.08,
          end: 0.45,
          child: Text(
            contenders.isNotEmpty
                ? 'These are your highest rated. Rank your top five of '
                      '${w.year} and they lead your recap and your profile.'
                : 'Rank your top five of ${w.year} and they lead your '
                      'recap and your profile.',
            style: WrappedType.body(context),
          ),
        ),
        const SlideGap(32),
        LayoutBuilder(
          builder: (context, constraints) {
            const columns = 4;
            const gap = 10.0;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < books.length; i++)
                  Reveal(
                    animation: a,
                    start: 0.15 + i * 0.04,
                    end: 0.5 + i * 0.04,
                    child: WrappedCover(
                      book: books[i],
                      semanticLabel: books[i].title,
                      width: width,
                      palette: palette,
                    ),
                  ),
              ],
            );
          },
        ),
        if (env.onRankBooks case final onRank?) ...[
          const SlideGap(32),
          Reveal(
            animation: a,
            start: 0.6,
            end: 1,
            child: Center(
              child: FilledButton.icon(
                onPressed: onRank,
                icon: const Icon(Icons.format_list_numbered, size: 18),
                label: const Text('Rank your top books'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The small pill beside the eyebrow that opens the year's ranking.
class _EditChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _EditChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.14),
      shape: const StadiumBorder(),
      child: Semantics(
        container: true,
        button: true,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.format_list_numbered,
                  size: 16,
                  color: Colors.white,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: WrappedType.caption(
                    context,
                    alpha: 0.95,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Your people ──────────────────────────────────────────────────────────────

/// The author the year belonged to — their books fanned out, what went into
/// them, and how they rated — then the next authors down, and how widely the
/// year read. With no author read twice, the narrator heard most instead.
class PeopleSlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;

  const PeopleSlide({super.key, required this.env, required this.palette});

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) => _build(context, box.maxHeight));

  // Roughly what the slide takes, for fitting it to a short screen: the
  // heading, covers, figures and foot, then each row of the ranking.
  static const _baseHeight = 520.0;
  static const _rowHeight = 34.0;

  Widget _build(BuildContext context, double room) {
    final w = env.w;
    final a = env.entrance;
    final author = w.topAuthor;
    final narrator = w.topNarrator;

    final (String name, List<WrappedBook> books) = author ?? narrator!;
    final isAuthor = author != null;

    // What the hero's books add up to.
    final minutes = books.fold(0, (s, b) => s + b.minutes);
    final rated = books.where((b) => b.isRated).toList();
    // Reads, as booksFinished counts them: a reread is two of them.
    final reads = books.fold(0, (s, b) => s + b.timesFinished);
    final share =
        w.booksFinished == 0 ? 0 : (reads * 100 / w.booksFinished).round();
    // Each as a count and how to print it, so it can tick up.
    final figures = <(int, String Function(int), String)>[
      if (minutes > 0)
        (
          minutes,
          YearWrapped.formatMinutes,
          isAuthor ? 'reading them' : 'listening',
        ),
      if (rated.isNotEmpty)
        (
          (rated.fold(0.0, (s, b) => s + b.rating) / rated.length * 10)
              .round(),
          (tenths) => '${(tenths / 10).toStringAsFixed(1)}★',
          'avg rating',
        ),
      if (share > 0) (share, (v) => '$v%', 'of your books'),
    ];

    // The authors after the hero, as long as there's room.
    final List<(String, List<WrappedBook>)> ranking = isAuthor
        ? w.authorRanking.skip(1).toList()
        : const [];
    var rows = math.min(3, ranking.length);
    while (rows > 0 && _baseHeight + 30 + rows * _rowHeight > room) {
      rows--;
    }
    final next = ranking.take(rows).toList();

    // How widely the year read.
    final authors = w.authorRanking.length;
    final fresh = w.newAuthors;
    final reach = isAuthor && authors >= 3
        ? '${YearWrapped.plural(w.booksFinished, 'book')} from '
              '${YearWrapped.plural(authors, 'author')}'
              '${fresh != null && fresh > 0 ? ' · $fresh new to you' : ''}.'
        : null;

    return SlideBody(
      children: [
        SlideEyebrow(isAuthor ? 'Your authors' : 'Your narrator', entrance: a),
        const SizedBox(height: 14),
        Reveal(
          animation: a,
          start: 0.02,
          end: 0.4,
          child: Text(
            isAuthor
                ? '${books.length} books by'
                : '${books.length} audiobooks read by',
            style: WrappedType.headline(context, size: 26),
          ),
        ),
        const SizedBox(height: 4),
        Reveal(
          animation: a,
          start: 0.1,
          end: 0.5,
          child: Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: WrappedType.hero(
              context,
              size: 44,
              color: palette.accent,
            ).copyWith(height: 1.0),
          ),
        ),
        const SlideGap(24),
        Center(
          child: _CoverFan(books: books, env: env, palette: palette),
        ),
        if (figures.isNotEmpty) ...[
          const SlideGap(24),
          Reveal(
            animation: a,
            start: 0.45,
            end: 0.8,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < 3; i++)
                  Expanded(
                    child: i < figures.length
                        ? _Figure(
                            figure: figures[i],
                            animation: a,
                            start: 0.48 + i * 0.05,
                          )
                        : const SizedBox(),
                  ),
              ],
            ),
          ),
        ],
        if (next.isNotEmpty) ...[
          const SlideGap(26),
          Reveal(
            animation: a,
            start: 0.55,
            end: 0.85,
            lift: 8,
            child: Text(
              'NEXT MOST READ',
              style: WrappedType.eyebrow(context).copyWith(fontSize: 10),
            ),
          ),
          const SizedBox(height: 8),
          for (final (i, (who, theirs)) in next.indexed)
            Reveal(
              animation: a,
              start: 0.58 + i * 0.06,
              end: 0.88 + i * 0.04,
              child: _AuthorRow(rank: i + 2, name: who, books: theirs),
            ),
        ],
        if (reach != null) ...[
          const SlideGap(20),
          Reveal(
            animation: a,
            start: 0.7,
            end: 1,
            child: Text(reach, style: WrappedType.body(context)),
          ),
        ],
        if (isAuthor && narrator != null) ...[
          const SizedBox(height: 10),
          Reveal(
            animation: a,
            start: 0.75,
            end: 1,
            child: Row(
              children: [
                Icon(Icons.headphones, size: 18, color: palette.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${narrator.$1} narrated ${narrator.$2.length} of your '
                    'audiobooks.',
                    style: WrappedType.caption(context, alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A figure over its label, one of the row under the hero's covers.
class _Figure extends StatelessWidget {
  final (int, String Function(int), String) figure;
  final Animation<double> animation;

  /// When in the entrance it counts up.
  final double start;

  const _Figure({
    required this.figure,
    required this.animation,
    required this.start,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: CountUp(
            animation: animation,
            value: figure.$1,
            format: figure.$2,
            start: start,
            end: start + 0.4,
            style: WrappedType.hero(context, size: 26),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          figure.$3,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: WrappedType.caption(
            context,
            alpha: 0.7,
          ).copyWith(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

/// One of the authors after the hero: place, name, and their books and time.
class _AuthorRow extends StatelessWidget {
  final int rank;
  final String name;
  final List<WrappedBook> books;

  const _AuthorRow({
    required this.rank,
    required this.name,
    required this.books,
  });

  @override
  Widget build(BuildContext context) {
    final minutes = books.fold(0, (s, b) => s + b.minutes);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Text(
              '$rank',
              style: WrappedType.title(
                context,
                size: 15,
              ).copyWith(color: Colors.white.withValues(alpha: 0.85)),
            ),
          ),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: WrappedType.title(context, size: 16),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            [
              YearWrapped.plural(books.length, 'book'),
              if (minutes > 0) YearWrapped.formatMinutes(minutes),
            ].join(' · '),
            style: WrappedType.caption(
              context,
              alpha: 0.85,
            ).copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Up to four covers fanned like a hand of cards.
class _CoverFan extends StatelessWidget {
  final List<WrappedBook> books;
  final SlideEnv env;
  final WrappedPalette palette;

  const _CoverFan({
    required this.books,
    required this.env,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final shown = books.take(4).toList();
    const coverWidth = 88.0;
    final n = shown.length;
    final spread = n == 1 ? 0.0 : 0.16;

    return SizedBox(
      height: coverWidth * 1.6,
      width: coverWidth + (n - 1) * 46.0 + 30,
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (var i = 0; i < n; i++)
            AnimatedBuilder(
              animation: env.entrance,
              builder: (context, child) {
                final t = Curves.easeOutCubic.transform(
                  ((env.entrance.value - 0.2 - i * 0.06) / 0.4).clamp(0.0, 1.0),
                );
                final centered = i - (n - 1) / 2;
                return Opacity(
                  opacity: t,
                  child: Transform.translate(
                    offset: Offset(centered * 46 * t, (1 - t) * 30),
                    child: Transform.rotate(
                      angle: centered * spread * t,
                      child: child,
                    ),
                  ),
                );
              },
              child: WrappedCover(
                book: shown[i],
                semanticLabel: shown[i].title,
                width: coverWidth,
                palette: palette,
              ),
            ),
        ],
      ),
    );
  }
}

// ── How you read ─────────────────────────────────────────────────────────────

class FormatsSlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;

  const FormatsSlide({super.key, required this.env, required this.palette});

  static String _name(WrappedFormat f) => switch (f) {
    WrappedFormat.physical => 'Print',
    WrappedFormat.ebook => 'E-book',
    WrappedFormat.audio => 'Audiobook',
  };

  static IconData _icon(WrappedFormat f) => switch (f) {
    WrappedFormat.physical => Icons.menu_book,
    WrappedFormat.ebook => Icons.tablet_android,
    WrappedFormat.audio => Icons.headphones,
  };

  @override
  Widget build(BuildContext context) {
    final w = env.w;
    final a = env.entrance;
    final counts = w.formatCounts;
    final total = w.booksFinished;
    final ordered =
        WrappedFormat.values.where((f) => (counts[f] ?? 0) > 0).toList()
          ..sort((x, y) => counts[y]!.compareTo(counts[x]!));
    final top = ordered.first;
    final topShare = counts[top]! / total;
    final tied = ordered.length > 1 && counts[ordered[1]] == counts[top];

    final headline = tied
        ? 'A bit of\neverything.'
        : switch (top) {
            WrappedFormat.physical => 'Mostly\non paper.',
            WrappedFormat.ebook => 'Mostly\non screen.',
            WrappedFormat.audio => 'Mostly\nby ear.',
          };

    final colors = [
      palette.accent,
      Colors.white,
      Colors.white.withValues(alpha: 0.4),
    ];

    return SlideBody(
      children: [
        SlideEyebrow('How you read', entrance: a),
        const SizedBox(height: 14),
        Reveal(
          animation: a,
          start: 0.02,
          end: 0.4,
          child: Text(headline, style: WrappedType.headline(context, size: 36)),
        ),
        const SlideGap(40),
        if (!tied) ...[
          Reveal(
            animation: a,
            start: 0.1,
            end: 0.5,
            child: CountUp(
              animation: a,
              value: (topShare * 100).round(),
              format: (v) => '$v%',
              start: 0.15,
              end: 0.7,
              style: WrappedType.hero(context, size: 88, color: palette.accent),
            ),
          ),
          Reveal(
            animation: a,
            start: 0.18,
            end: 0.55,
            child: Text(
              'of your books were ${switch (top) {
                WrappedFormat.physical => 'in print',
                WrappedFormat.ebook => 'e-books',
                WrappedFormat.audio => 'audiobooks',
              }}.',
              style: WrappedType.body(context),
            ),
          ),
          const SizedBox(height: 26),
        ],
        // One bar, split by format, growing in from the left.
        AnimatedBuilder(
          animation: a,
          builder: (context, _) {
            final t = Curves.easeOutCubic.transform(
              ((a.value - 0.3) / 0.45).clamp(0.0, 1.0),
            );
            return ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    for (var i = 0; i < ordered.length; i++)
                      Expanded(
                        flex: math.max(
                          1,
                          (counts[ordered[i]]! * 1000 * t).round(),
                        ),
                        child: Container(
                          margin: EdgeInsets.only(
                            right: i == ordered.length - 1 ? 0 : 3,
                          ),
                          color: colors[i],
                        ),
                      ),
                    // The unfilled remainder while the bar grows.
                    if (t < 1)
                      Expanded(
                        flex: math.max(1, (total * 1000 * (1 - t)).round()),
                        child: const SizedBox(),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 22),
        for (var i = 0; i < ordered.length; i++)
          Reveal(
            animation: a,
            start: 0.5 + i * 0.1,
            end: 0.85 + i * 0.05,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: colors[i],
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    _icon(ordered[i]),
                    size: 18,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _name(ordered[i]),
                      style: WrappedType.title(context, size: 17),
                    ),
                  ),
                  Text(
                    YearWrapped.plural(counts[ordered[i]]!, 'book'),
                    style: WrappedType.body(context, alpha: 0.85),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
