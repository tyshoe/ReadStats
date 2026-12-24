import 'dart:math' as math;

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:read_stats/domain/wrapped_story.dart';
import 'package:read_stats/domain/year_wrapped.dart';
import 'package:read_stats/ui/pages/wrapped/slides/wrapped_slide_view.dart';
import 'package:read_stats/ui/pages/wrapped/wrapped_style.dart';

// ── Reader personality ───────────────────────────────────────────────────────

class PersonalitySlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;

  const PersonalitySlide({super.key, required this.env, required this.palette});

  @override
  Widget build(BuildContext context) {
    final p = env.w.personality!;
    final a = env.entrance;
    final pop = CurvedAnimation(
      parent: a,
      curve: const Interval(0.1, 0.6, curve: Curves.elasticOut),
    );

    return SlideBody(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: double.infinity,
          child: SlideEyebrow('Your reader personality', entrance: a),
        ),
        const SlideGap(40),
        AnimatedBuilder(
          animation: pop,
          builder: (context, child) => Transform.scale(
            scale: 0.4 + 0.6 * pop.value,
            child: Opacity(
              opacity: (a.value / 0.15).clamp(0.0, 1.0),
              child: child,
            ),
          ),
          child: Container(
            width: 148,
            height: 148,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.12),
              border: Border.all(
                color: palette.accent.withValues(alpha: 0.7),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: palette.accent.withValues(alpha: 0.45),
                  blurRadius: 60,
                  spreadRadius: 6,
                ),
              ],
            ),
            child: Icon(
              personalityIcon(p.trait),
              size: 72,
              color: palette.accent,
            ),
          ),
        ),
        const SlideGap(40),
        Reveal(
          animation: a,
          start: 0.3,
          end: 0.65,
          child: Text(
            'You’re',
            textAlign: TextAlign.center,
            style: WrappedType.title(
              context,
              size: 20,
            ).copyWith(color: Colors.white.withValues(alpha: 0.85)),
          ),
        ),
        const SizedBox(height: 4),
        Reveal(
          animation: a,
          start: 0.35,
          end: 0.7,
          lift: 40,
          child: Text(
            p.title,
            textAlign: TextAlign.center,
            style: WrappedType.hero(context, size: 46).copyWith(height: 1.0),
          ),
        ),
        const SizedBox(height: 14),
        Reveal(
          animation: a,
          start: 0.45,
          end: 0.8,
          child: Text(
            p.tagline,
            textAlign: TextAlign.center,
            style: WrappedType.body(context, alpha: 0.88),
          ),
        ),
        const SlideGap(32),
        Reveal(
          animation: a,
          start: 0.6,
          end: 0.95,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: Text(
              p.evidence,
              textAlign: TextAlign.center,
              style: WrappedType.title(context, size: 16),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Discoveries ──────────────────────────────────────────────────────────────

class DiscoveriesSlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;

  const DiscoveriesSlide({super.key, required this.env, required this.palette});

  @override
  Widget build(BuildContext context) {
    final facts = env.story.facts;
    final a = env.entrance;

    return SlideBody(
      children: [
        SlideEyebrow('Unexpected discoveries', entrance: a),
        const SizedBox(height: 14),
        Reveal(
          animation: a,
          start: 0.02,
          end: 0.4,
          child: Text(
            facts.length == 1
                ? 'Something you\nmight have missed.'
                : 'Things you\nmight have missed.',
            style: WrappedType.headline(context, size: 32),
          ),
        ),
        const SlideGap(30),
        for (var i = 0; i < facts.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Divider(
                height: 1,
                color: Colors.white.withValues(alpha: 0.15),
              ),
            ),
          Reveal(
            animation: a,
            start: 0.15 + i * 0.14,
            end: 0.55 + i * 0.12,
            lift: 32,
            child: _FactRow(
              fact: facts[i],
              accent: palette.accent,
              animation: a,
              start: 0.18 + i * 0.14,
            ),
          ),
        ],
      ],
    );
  }
}

class _FactRow extends StatelessWidget {
  final WrappedFact fact;
  final Color accent;
  final Animation<double> animation;

  /// When in the entrance the figure counts up.
  final double start;

  const _FactRow({
    required this.fact,
    required this.accent,
    required this.animation,
    required this.start,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          fact.label.toUpperCase(),
          style: WrappedType.eyebrow(context).copyWith(fontSize: 11),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: switch ((fact.amount, fact.format)) {
            (final amount?, final format?) => CountUp(
              animation: animation,
              value: amount,
              format: format,
              start: start,
              end: math.min(1, start + 0.45),
              style: WrappedType.hero(context, size: 52, color: accent),
            ),
            _ => Text(
              fact.value,
              maxLines: 1,
              style: WrappedType.hero(context, size: 52, color: accent),
            ),
          },
        ),
        const SizedBox(height: 4),
        Text(
          fact.detail,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: WrappedType.body(context),
        ),
      ],
    );
  }
}

// ── Finale ───────────────────────────────────────────────────────────────────

class FinaleSlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;

  const FinaleSlide({super.key, required this.env, required this.palette});

  @override
  Widget build(BuildContext context) {
    final a = env.entrance;
    final poster = Reveal(
      animation: a,
      start: 0,
      end: 0.5,
      lift: 40,
      child: WrappedPoster(story: env.story, palette: palette, animation: a),
    );

    if (env.shareMode) {
      // Shrinks rather than overflows should a year's layout run tall.
      return LayoutBuilder(
        builder: (context, box) => Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: box.maxWidth,
              child: WrappedPoster(
                story: env.story,
                palette: palette,
                framed: false,
              ),
            ),
          ),
        ),
      );
    }

    final jumpable = [
      for (var i = 0; i < env.story.slides.length; i++)
        if (env.story.slides[i] != WrappedSlide.finale) i,
    ];

    // Ranking is the reader's to do, so an unranked year asks, just under
    // the card rather than on it.
    final onRank = env.w.topRanked.isEmpty && env.w.finished.length >= 2
        ? env.onRankBooks
        : null;

    return Column(
      children: [
        Expanded(
          child: Center(child: SingleChildScrollView(child: poster)),
        ),
        if (onRank != null)
          Reveal(
            animation: a,
            start: 0.3,
            end: 0.7,
            child: TextButton.icon(
              onPressed: onRank,
              icon: const Icon(Icons.format_list_numbered, size: 18),
              label: const Text('Rank your top 5'),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ),
        const SizedBox(height: 16),
        Reveal(
          animation: a,
          start: 0.35,
          end: 0.75,
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: env.onReplay,
                  icon: const Icon(Icons.replay, size: 18),
                  label: const Text('Replay'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: env.onShare,
                  icon: const Icon(FluentIcons.share_16_filled, size: 18),
                  label: const Text('Share'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Reveal(
          animation: a,
          start: 0.45,
          end: 0.85,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('JUMP BACK IN', style: WrappedType.eyebrow(context)),
              const SizedBox(height: 10),
              SizedBox(
                height: _JumpCard.height,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  // Lets the cards run to the screen's edge as they scroll,
                  // rather than being cut off at the slide's margin.
                  clipBehavior: Clip.none,
                  itemCount: jumpable.length + env.otherYears.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    if (i < jumpable.length) {
                      final index = jumpable[i];
                      final slide = env.story.slides[index];
                      return _JumpCard(
                        label: slide.label,
                        icon: _slideIcon(slide, env.w),
                        palette: WrappedPalette.of(slide, env.w),
                        onTap: () => env.onJump?.call(index),
                      );
                    }
                    final year = env.otherYears[i - jumpable.length];
                    return _JumpCard(
                      label: '$year recap',
                      icon: Icons.history,
                      onTap: () => env.onOpenYear?.call(year),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static IconData _slideIcon(WrappedSlide slide, YearWrapped w) =>
      switch (slide) {
        WrappedSlide.intro => Icons.auto_awesome,
        WrappedSlide.numbers => Icons.bar_chart,
        WrappedSlide.shape => Icons.show_chart,
        WrappedSlide.rhythm => Icons.local_fire_department,
        WrappedSlide.timing => Icons.schedule,
        WrappedSlide.bigBooks => Icons.menu_book,
        WrappedSlide.mostTime => Icons.hourglass_bottom,
        WrappedSlide.byRating => Icons.star,
        WrappedSlide.bookOfYear => Icons.emoji_events,
        WrappedSlide.people => Icons.person,
        WrappedSlide.formats => Icons.category,
        WrappedSlide.personality =>
          w.personality == null
              ? Icons.face
              : personalityIcon(w.personality!.trait),
        WrappedSlide.discoveries => Icons.lightbulb,
        WrappedSlide.finale => Icons.summarize,
      };
}

/// A small card that drops back into one part of the story, drawn in that
/// slide's own colours so it reads as a glimpse of it. Without a [palette] it
/// is a quiet outlined card — another year's Wrapped rather than this one's.
class _JumpCard extends StatelessWidget {
  static const double height = 92;
  static const double width = 84;

  final String label;
  final IconData icon;
  final WrappedPalette? palette;
  final VoidCallback onTap;

  const _JumpCard({
    required this.label,
    required this.icon,
    required this.onTap,
    this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final radius = BorderRadius.circular(16);
    return SizedBox(
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: p == null
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: p.gradient.skip(1).toList(),
                ),
          color: p == null ? Colors.white.withValues(alpha: 0.06) : null,
          border: Border.all(
            color: Colors.white.withValues(alpha: p == null ? 0.28 : 0.14),
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Semantics(
            container: true,
            button: true,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 8, 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.22),
                      ),
                      child: Icon(
                        icon,
                        size: 17,
                        color: p?.accent ?? Colors.white,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: WrappedType.caption(context, alpha: 1).copyWith(
                        fontSize: 12,
                        height: 1.15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The year's three headline figures — books, time, pages — each left out
/// when the year has none of it.
List<(int, String Function(int), String)> _headline(YearWrapped w) => [
  if (w.booksFinished > 0)
    (
      w.booksFinished,
      YearWrapped.formatNumber,
      w.booksFinished == 1 ? 'book' : 'books',
    ),
  // Whole hours: with its minutes the time is too wide for its third of the
  // card. A year of under an hour has only those.
  if (w.minutes >= 60)
    (w.minutes ~/ 60, (v) => '${YearWrapped.formatNumber(v)}h', 'read')
  else if (w.minutes > 0)
    (w.minutes, YearWrapped.formatMinutes, 'read'),
  if (w.displayPages > 0)
    (w.displayPages, YearWrapped.formatNumber, 'pages'),
];

/// The year's books for the summary, under their heading: the reader's own
/// top five where they ranked the year; else the highest rated, favourites
/// first among equals; else the one book Wrapped could name; else none.
(String?, List<WrappedBook>) _yearList(YearWrapped w) {
  if (w.topRanked.isNotEmpty) {
    return ('TOP BOOKS', w.topRanked.take(5).toList());
  }
  if (w.ratedBooks.isNotEmpty) {
    return ('HIGHEST RATED', w.highestRated.take(5).toList());
  }
  if (w.bookOfTheYear case (final book, _)) {
    return ('BOOK OF THE YEAR', [book]);
  }
  return (null, const []);
}

/// The year on one card — the thing most worth posting. A stat sheet: three
/// headline figures, sessions and the average rating on a quieter line
/// under them, and the year's top books by name. Any figure the year has no data for drops out, and the rest close
/// up.
///
/// Headed by the year and the feature's name in one line, and signed with
/// the ReadStats mark at the foot, on screen as in the share image, so the
/// card carries its source wherever it goes.
class WrappedPoster extends StatelessWidget {
  final WrappedStory story;
  final WrappedPalette palette;

  /// Whether to draw the card's panel and border. Off in the share image,
  /// where the whole frame is the canvas and the layout sits on it as is.
  final bool framed;

  /// The slide's entrance, which counts the headline figures up. Complete
  /// by default, as in the share image.
  final Animation<double> animation;

  const WrappedPoster({
    super.key,
    required this.story,
    required this.palette,
    this.framed = true,
    this.animation = kAlwaysCompleteAnimation,
  });

  @override
  Widget build(BuildContext context) {
    final w = story.wrapped;

    final headline = _headline(w);

    // A quieter line under the headline figures, not a second grid of them.
    final details = <(String, String)>[
      if (w.sessions > 0)
        (
          YearWrapped.formatNumber(w.sessions),
          w.sessions == 1 ? 'session' : 'sessions',
        ),
      if (w.ratedBooks.isNotEmpty)
        ('${w.averageRating.toStringAsFixed(1)}★', 'average rating'),
    ];

    final (listTitle, list) = _yearList(w);

    // The share image has the whole 9:16 frame to itself, so the same layout
    // opens up there: larger type and more air between its parts.
    final k = framed ? 1.0 : 1.22;
    double gap(double v) => framed ? v : v * 1.45;

    final divider = Divider(
      height: gap(26),
      color: Colors.white.withValues(alpha: 0.15),
    );

    return Container(
      width: double.infinity,
      padding: framed
          ? const EdgeInsets.fromLTRB(22, 20, 22, 18)
          : EdgeInsets.zero,
      decoration: framed
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              color: Colors.black.withValues(alpha: 0.28),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // The year and the name, with the year's #1 cover beside them —
          // the card's one picture.
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShaderMask(
                      shaderCallback: (rect) => LinearGradient(
                        colors: [Colors.white, palette.accent],
                      ).createShader(rect),
                      child: Text(
                        '${w.year}',
                        style: WrappedType.hero(context, size: 52 * k),
                      ),
                    ),
                    Text(
                      'Recap',
                      style: WrappedType.title(context, size: 24 * k),
                    ),
                  ],
                ),
              ),
              if (list.isNotEmpty)
                Transform.rotate(
                  angle: 0.05,
                  child: WrappedCover(
                    book: list.first,
                    semanticLabel: null,
                    width: 78 * k,
                    palette: palette,
                  ),
                ),
            ],
          ),
          if (headline.isNotEmpty) ...[
            SizedBox(height: gap(16)),
            _StatRow(
              cells: headline,
              size: 32 * k,
              labelSize: 12 * k,
              animation: animation,
            ),
          ],
          if (details.isNotEmpty) ...[
            SizedBox(height: gap(12)),
            Text.rich(
              TextSpan(
                children: [
                  for (final (i, (value, label)) in details.indexed) ...[
                    if (i > 0) const TextSpan(text: '   ·   '),
                    TextSpan(
                      text: value,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    TextSpan(text: ' $label'),
                  ],
                ],
              ),
              style: WrappedType.caption(
                context,
                alpha: 0.7,
              ).copyWith(fontSize: 14 * k, fontWeight: FontWeight.w600),
            ),
          ],
          if (listTitle != null) ...[
            divider,
            Text(
              listTitle,
              style: WrappedType.eyebrow(context).copyWith(fontSize: 10 * k),
            ),
            SizedBox(height: gap(8)),
            for (final (i, b) in list.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : gap(8)),
                // Counts down from the bottom, #1 last.
                child: Reveal(
                  animation: animation,
                  start: 0.3 + (list.length - 1 - i) * 0.07,
                  end: 0.55 + (list.length - 1 - i) * 0.07,
                  lift: 14,
                  child: MergeSemantics(
                    child: _ListRow(
                      rank: i + 1,
                      book: b,
                      palette: palette,
                      numbered: list.length > 1,
                      // Titles run long; they stay near the card's size so
                      // fewer are cut short.
                      scale: framed ? 1 : 1.04,
                    ),
                  ),
                ),
              ),
          ],
          SizedBox(height: gap(16)),
          WrappedBrand(
            alignment: MainAxisAlignment.end,
            iconSize: 22 * k,
            fontSize: 15 * k,
          ),
        ],
      ),
    );
  }
}

/// Up to three figures side by side in equal columns, each over its label.
class _StatRow extends StatelessWidget {
  /// Each a count, how to print it, and its label.
  final List<(int, String Function(int), String)> cells;
  final double size;
  final double labelSize;

  /// Counts the figures up over its opening; complete by default.
  final Animation<double> animation;

  const _StatRow({
    required this.cells,
    required this.size,
    this.labelSize = 12,
    this.animation = kAlwaysCompleteAnimation,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      // A figure as wide as its column still stops short of the next.
      spacing: 14,
      children: [
        for (var i = 0; i < 3; i++)
          Expanded(
            child: i < cells.length
                ? MergeSemantics(
                    // A figure with its label.
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: CountUp(
                            animation: animation,
                            value: cells[i].$1,
                            format: cells[i].$2,
                            start: 0.1 + i * 0.06,
                            end: 0.65 + i * 0.06,
                            style: WrappedType.hero(context, size: size),
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          cells[i].$3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WrappedType.caption(context, alpha: 0.7)
                              .copyWith(
                                fontSize: labelSize,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                      ),
                  )
                : const SizedBox(),
          ),
      ],
    );
  }
}

/// One book on the card's list: its place, the title and its stars. The
/// #1's cover heads the card instead of a thumbnail here.
class _ListRow extends StatelessWidget {
  final int rank;
  final WrappedBook book;
  final WrappedPalette palette;

  /// Whether to show [rank]: not for a list of one.
  final bool numbered;

  /// Grows the row's type, for the share image.
  final double scale;

  const _ListRow({
    required this.rank,
    required this.book,
    required this.palette,
    required this.numbered,
    this.scale = 1,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (numbered)
          SizedBox(
            width: 18 * scale,
            child: Text(
              '$rank',
              style: WrappedType.title(context, size: 14 * scale).copyWith(
                color: rank == 1
                    ? palette.accent
                    : Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ),
        Expanded(
          child: Text(
            book.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: WrappedType.title(context, size: 15 * scale),
          ),
        ),
        if (book.isRated) ...[
          const SizedBox(width: 8),
          WrappedStars(rating: book.rating, size: 11 * scale),
        ],
      ],
    );
  }
}
