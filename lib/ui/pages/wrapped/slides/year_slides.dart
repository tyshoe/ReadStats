import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/utils/reading_clock.dart';
import 'package:read_stats/domain/chart_descriptions.dart';
import 'package:read_stats/domain/wrapped_story.dart';
import 'package:read_stats/domain/year_wrapped.dart';
import 'package:read_stats/ui/pages/wrapped/slides/timing_sky.dart';
import 'package:read_stats/ui/pages/wrapped/slides/wrapped_slide_view.dart';
import 'package:read_stats/ui/pages/wrapped/wrapped_style.dart';
import 'package:read_stats/ui/widgets/chart_semantics.dart';

// ── Intro ────────────────────────────────────────────────────────────────────

class IntroSlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;

  const IntroSlide({super.key, required this.env, required this.palette});

  @override
  Widget build(BuildContext context) {
    final w = env.w;
    final a = env.entrance;

    // Lead with books when there are any; a year of sessions without a finish
    // still has its hours, pages or sittings to open on.
    final (int value, String Function(int) format, String label) lead =
        w.booksFinished > 0
            ? (
                w.booksFinished,
                YearWrapped.formatNumber,
                w.booksFinished == 1 ? 'book finished' : 'books finished'
              )
            : w.minutes > 0
                ? (w.minutes, YearWrapped.formatMinutes, 'spent reading')
                : w.displayPages > 0
                    ? (w.displayPages, YearWrapped.formatNumber, 'pages read')
                    : (
                        w.sessions,
                        YearWrapped.formatNumber,
                        w.sessions == 1 ? 'reading session' : 'reading sessions'
                      );

    // Nothing follows a share image.
    final onward = env.shareMode ? '' : ' Let’s look back.';
    // Something of the year's own where there is one: a streak worth the
    // name says more than a line any year could have.
    final opener = w.booksFinished == 0
        ? 'No finish line crossed yet — but the reading still counts.'
        : w.longestStreak >= 7
            ? 'Your longest streak ran ${w.longestStreak} days.$onward'
            : w.booksFinished == 1
                ? 'One book, start to finish.$onward'
                : 'Here’s how it all added up.';

    final body = SlideBody(
      children: [
        SlideEyebrow('ReadStats Recap', entrance: a),
        const SlideGap(24),
        Reveal(
          animation: a,
          start: 0.05,
          end: 0.45,
          lift: 40,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: ShaderMask(
              shaderCallback: (rect) => LinearGradient(
                colors: [Colors.white, palette.accent],
              ).createShader(rect),
              child: Text('${w.year}',
                  style: WrappedType.hero(context, size: 132)),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Reveal(
          animation: a,
          start: 0.15,
          end: 0.55,
          child: Text(
            w.isInProgress
                ? 'Your year in reading,\nso far.'
                : 'Your year\nin reading.',
            style: WrappedType.headline(context, size: 34),
          ),
        ),
        const SlideGap(64),
        Reveal(
          animation: a,
          start: 0.35,
          end: 0.75,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: CountUp(
              animation: a,
              value: lead.$1,
              format: lead.$2,
              start: 0.4,
              end: 0.95,
              style: WrappedType.hero(context, size: 84, color: palette.accent),
            ),
          ),
        ),
        Reveal(
          animation: a,
          start: 0.42,
          end: 0.8,
          child: Text(lead.$3, style: WrappedType.title(context, size: 22)),
        ),
        const SizedBox(height: 14),
        Reveal(
          animation: a,
          start: 0.55,
          end: 0.95,
          child: Text(opener, style: WrappedType.body(context)),
        ),
      ],
    );

    // The hint stays at the foot, under the centred story.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: body),
        if (!env.shareMode)
          Reveal(
            animation: a,
            start: 0.75,
            end: 1,
            lift: 8,
            child: Row(
              children: [
                Icon(Icons.touch_app,
                    size: 18, color: Colors.white.withValues(alpha: 0.6)),
                const SizedBox(width: 8),
                Text('Tap to begin', style: WrappedType.caption(context)),
              ],
            ),
          ),
      ],
    );
  }
}

// ── The year in numbers ──────────────────────────────────────────────────────

class NumbersSlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;

  const NumbersSlide({super.key, required this.env, required this.palette});

  @override
  Widget build(BuildContext context) {
    final w = env.w;
    final a = env.entrance;

    // Time leads where the reader times sessions, with the sessions it was
    // spread over as its context. Pages only stand in for a reader who
    // doesn't time anything.
    final timed = w.minutes > 0;
    final rows = <(int, String Function(int), String)>[
      if (!timed && w.displayPages > 0)
        (
          w.displayPages,
          YearWrapped.formatNumber,
          w.pagesAreFromBooks ? 'pages across your finished books' : 'pages read'
        ),
      if (!timed && w.sessions > 0)
        (
          w.sessions,
          YearWrapped.formatNumber,
          w.sessions == 1 ? 'reading session' : 'reading sessions'
        ),
    ];

    // Whole days only: "more than 3 days" lands where "3.6 days" makes the
    // reader do the sum.
    final days = w.minutes ~/ 1440;
    final footnotes = <String>[
      if (days > 0)
        w.minutes % 1440 == 0
            ? 'That’s ${YearWrapped.plural(days, 'full day')}.'
            : days == 1
                ? 'That’s more than a full day.'
                : 'That’s more than $days days.',
      if (w.avgSessionMinutes > 0)
        'About ${YearWrapped.formatMinutes(w.avgSessionMinutes)} each time '
            'you sat down.',
    ];

    return SlideBody(
      children: [
        SlideEyebrow('${w.year} at a glance', entrance: a),
        const SizedBox(height: 14),
        Reveal(
          animation: a,
          start: 0.02,
          end: 0.4,
          child: Text(
              timed
                  ? 'You put in\nthe hours.'
                  : w.displayPages > 0
                      ? 'Page after\npage.'
                      : 'You kept\nshowing up.',
              style: WrappedType.headline(context)),
        ),
        const SlideGap(36),
        if (timed)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Reveal(
              animation: a,
              start: 0.15,
              end: 0.55,
              lift: 36,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Over ${YearWrapped.plural(w.sessions, 'session')}, '
                    'you read for',
                    style: WrappedType.title(context),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: CountUp(
                      animation: a,
                      value: w.minutes,
                      format: YearWrapped.formatMinutes,
                      start: 0.18,
                      end: 0.75,
                      style: WrappedType.hero(context,
                          size: 80, color: palette.accent),
                    ),
                  ),
                ],
              ),
            ),
          ),
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Reveal(
              animation: a,
              start: 0.15 + i * 0.1,
              end: 0.55 + i * 0.1,
              lift: 36,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: CountUp(
                      animation: a,
                      value: rows[i].$1,
                      format: rows[i].$2,
                      start: 0.18 + i * 0.1,
                      end: 0.75 + i * 0.05,
                      style: WrappedType.hero(
                        context,
                        size: i == 0 ? 64 : 48,
                        color: i == 0 ? palette.accent : Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(rows[i].$3, style: WrappedType.body(context)),
                ],
              ),
            ),
          ),
        // The star average is told on the By rating slide.
        if (env.story.vsLastYear case final vs?)
          Reveal(
            animation: a,
            start: 0.65,
            end: 1,
            child: Row(
              children: [
                Icon(vs.up ? Icons.trending_up : Icons.trending_down,
                    size: 22, color: palette.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(vs.text,
                      style: WrappedType.body(context, alpha: 0.95)
                          .copyWith(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        if (footnotes.isNotEmpty) ...[
          const SlideGap(28),
          for (final line in footnotes)
            Reveal(
              animation: a,
              start: 0.7,
              end: 1,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child:
                    Text(line, style: WrappedType.body(context, alpha: 0.9)),
              ),
            ),
        ],
      ],
    );
  }
}

// ── The year's shape ─────────────────────────────────────────────────────────

class ShapeSlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;

  const ShapeSlide({super.key, required this.env, required this.palette});

  @override
  Widget build(BuildContext context) {
    final w = env.w;
    final a = env.entrance;
    final measure = w.primaryMeasure;
    final values = w.byMonth(measure);
    final peak = w.peakMonth!;
    final peakValue = values[peak - 1];
    final lastMonth = w.isInProgress ? DateTime.now().month : 12;
    // Months before reading began are drawn as faintly as months still to
    // come: the reader wasn't here yet, which is not the same as a gap.
    final firstMonth = w.firstActiveMonth ?? 1;

    final unit = switch (measure) {
      WrappedMeasure.minutes => 'Reading time',
      WrappedMeasure.pages => 'Pages read',
      WrappedMeasure.sessions => 'Sessions',
      WrappedMeasure.books => 'Books finished',
    };

    // The chart already shows which month led, so the words give what it
    // can't: the usual month, and how many months had reading at all.
    // A month counts if anything was read in it, whatever the chart
    // measures. The month under way only counts once it has some reading:
    // December 2nd is not a month off.
    bool read(int m) =>
        w.sessionsByMonth[m - 1] > 0 || w.booksByMonth[m - 1] > 0;
    final last = read(lastMonth) ? lastMonth : w.lastCompleteMonth;
    final months = [
      for (var m = firstMonth; m <= last; m++)
        if (read(m)) m,
    ];
    final measured = [
      for (final m in months)
        if (values[m - 1] > 0) values[m - 1],
    ];
    final average = measured.isEmpty
        ? 0
        : (measured.fold(0, (s, v) => s + v) / measured.length).round();
    final span = last - firstMonth + 1;
    final headline = months.length >= span
        ? 'Not a month\nwithout reading.'
        : 'Reading in ${months.length}\nof $span months.';
    final averageLine = average <= 0
        ? null
        : 'About ${w.formatMeasure(measure, average)} in a typical month '
            'you read.';

    return SlideBody(
      children: [
        SlideEyebrow('Your reading journey', entrance: a),
        const SizedBox(height: 14),
        Reveal(
          animation: a,
          start: 0.02,
          end: 0.4,
          child:
              Text(headline, style: WrappedType.headline(context, size: 36)),
        ),
        if (averageLine != null) ...[
          const SizedBox(height: 10),
          Reveal(
            animation: a,
            start: 0.1,
            end: 0.5,
            child: Text(averageLine, style: WrappedType.body(context)),
          ),
        ],
        const SlideGap(40),
        Reveal(
          animation: a,
          start: 0.15,
          end: 0.4,
          lift: 8,
          child: Text(unit.toUpperCase(),
              style: WrappedType.eyebrow(context).copyWith(fontSize: 10)),
        ),
        const SizedBox(height: 10),
        ChartSemantics(
          label: describeChart(
            [
              for (var m = firstMonth; m <= lastMonth; m++)
                ChartPoint(
                  DateFormat('MMMM').format(DateTime(w.year, m)),
                  values[m - 1],
                  partial: w.isInProgress && m == lastMonth,
                ),
            ],
            lead: 'By month',
            unit: 'month',
            amount: (v) => measure == WrappedMeasure.minutes
                ? spokenMinutes(v)
                : w.formatMeasure(measure, v),
            trend: true,
          ),
          child: SizedBox(
          height: 200,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var m = 1; m <= 12; m++)
                Expanded(
                  child: _MonthBar(
                    animation: a,
                    index: m - 1,
                    fraction: peakValue == 0 ? 0 : values[m - 1] / peakValue,
                    isPeak: m == peak,
                    isQuiet: false,
                    isOutside: m > lastMonth || m < firstMonth,
                    label: DateFormat('MMMMM').format(DateTime(w.year, m)),
                    value: m == peak
                        ? (measure == WrappedMeasure.minutes
                            ? YearWrapped.formatMinutes(peakValue)
                            : YearWrapped.formatNumber(peakValue))
                        : null,
                    accent: palette.accent,
                  ),
                ),
            ],
          ),
          ),
        ),
      ],
    );
  }
}

class _MonthBar extends StatelessWidget {
  final Animation<double> animation;
  final int index;
  final double fraction;
  final bool isPeak;
  final bool isQuiet;

  /// Before the year's reading began, or still to come.
  final bool isOutside;
  final String label;

  /// Printed above the bar — the peak's figure.
  final String? value;
  final Color accent;

  /// The labels' color, where white wouldn't show.
  final Color? labelColor;

  /// When in the entrance the first bar starts to grow; each after it a
  /// beat later.
  final double delay;

  const _MonthBar({
    required this.animation,
    required this.index,
    required this.fraction,
    required this.isPeak,
    required this.isQuiet,
    required this.isOutside,
    required this.label,
    required this.accent,
    this.value,
    this.labelColor,
    this.delay = 0.2,
  });

  @override
  Widget build(BuildContext context) {
    final grow = CurvedAnimation(
      parent: animation,
      curve: Interval(
        delay + index * 0.025,
        math.min(1, delay + index * 0.025 + 0.4),
        curve: Curves.easeOutBack,
      ),
    );
    final color = isPeak
        ? accent
        : isOutside
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.white.withValues(alpha: isQuiet ? 0.22 : 0.42);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // The figure rides the top of the bar, free to run wider than it;
          // room is kept for it above the tallest bar.
          Expanded(
            child: AnimatedBuilder(
              animation: grow,
              builder: (context, _) => LayoutBuilder(
                builder: (context, box) {
                  final room = value == null ? 0.0 : 18.0;
                  final height = (box.maxHeight - room) *
                      (math.max(fraction, 0.025) * grow.value).clamp(0.0, 1.0);
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (value != null)
                        SizedBox(
                          height: room,
                          child: OverflowBox(
                            maxWidth: 80,
                            child: Opacity(
                              opacity: grow.value.clamp(0.0, 1.0),
                              child: Text(
                                value!,
                                maxLines: 1,
                                style: WrappedType.caption(context, alpha: 1)
                                    .copyWith(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                  color: accent,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Container(
                        height: height,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: isPeak
                              ? [
                                  BoxShadow(
                                    color: accent.withValues(alpha: 0.5),
                                    blurRadius: 18,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 8),
          // The label arrives with its bar rather than waiting under an
          // empty chart.
          AnimatedBuilder(
            animation: grow,
            builder: (context, child) => Opacity(
              opacity: grow.value.clamp(0.0, 1.0),
              child: child,
            ),
            child: Text(
              label,
              style: WrappedType.caption(context,
                      alpha: isPeak ? 1 : (isOutside ? 0.4 : 0.75))
                  .copyWith(
                      color: labelColor?.withValues(alpha: isPeak ? 1 : 0.85),
                      fontWeight: isPeak ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Rhythm ───────────────────────────────────────────────────────────────────

class RhythmSlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;

  const RhythmSlide({super.key, required this.env, required this.palette});

  @override
  Widget build(BuildContext context) {
    final w = env.w;
    final a = env.entrance;
    // Measured from the first day read when that came after January: someone
    // who started in September didn't skip the spring, they weren't here yet.
    final first = w.readingDays.isEmpty
        ? null
        : w.readingDays.reduce((a, b) => a.isBefore(b) ? a : b);
    final lateStart = first != null && first.month > 1;
    final span = lateStart
        ? w.daysElapsed - first.difference(DateTime(w.year)).inDays
        : w.daysElapsed;
    final share = span <= 0 ? 0 : w.activeDays / span;
    final shareLine = lateStart
        ? '${(share * 100).round()}% of the days since your first session '
            'on ${DateFormat('MMMM d').format(first)}.'
        : '${(share * 100).round()}% of ${w.year}'
            '${w.isInProgress ? ' so far' : ''}.';

    return SlideBody(
      children: [
        SlideEyebrow('Your rhythm', entrance: a),
        const SizedBox(height: 14),
        Reveal(
          animation: a,
          start: 0.02,
          end: 0.4,
          child: Text('You read on', style: WrappedType.headline(context)),
        ),
        Reveal(
          animation: a,
          start: 0.08,
          end: 0.5,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              CountUp(
                animation: a,
                value: w.activeDays,
                start: 0.1,
                end: 0.7,
                style:
                    WrappedType.hero(context, size: 80, color: palette.accent),
              ),
              const SizedBox(width: 10),
              Text('days', style: WrappedType.headline(context)),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Reveal(
          animation: a,
          start: 0.15,
          end: 0.55,
          child: Text(shareLine, style: WrappedType.body(context)),
        ),
        const SlideGap(36),
        ChartSemantics(
          label: describeReadingDays(
            w.readingDays,
            from: first ?? DateTime(w.year),
            to: w.isInProgress ? DateTime.now() : DateTime(w.year, 12, 31),
          ),
          child: _YearDots(env: env, accent: palette.accent),
        ),
        const SlideGap(32),
        Reveal(
          animation: a,
          start: 0.65,
          end: 1,
          child: Row(
            children: [
              if (w.longestStreak >= 2)
                Expanded(
                  child: _MiniStat(
                    value: '${w.longestStreak} days',
                    label: w.longestStreakStart == null
                        ? 'longest streak'
                        : 'longest streak, from '
                            '${DateFormat('MMM d').format(w.longestStreakStart!)}',
                  ),
                ),
              if (w.weeksSpanned >= 4)
                Expanded(
                  child: _MiniStat(
                    value: '${w.activeWeeks} of ${w.weeksSpanned}',
                    label: 'weeks with reading',
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── When you read ────────────────────────────────────────────────────────────

/// The hours and the days: which part of the day held the most reading, and
/// which day of the week. No percentages — the shape says it,
/// and the night owl and early bird personalities give the figure when it
/// is a strong one.
class TimingSlide extends StatelessWidget {
  final SlideEnv env;
  final WrappedPalette palette;

  const TimingSlide({super.key, required this.env, required this.palette});

  // Indexed like kDaypartLabels.
  static const _partsPlural = [
    'Mornings',
    'Afternoons',
    'Evenings',
    'Late nights',
  ];
  static const _partHours = [
    '5am and noon',
    'noon and 5pm',
    '5pm and 10pm',
    '10pm and 5am',
  ];

  @override
  Widget build(BuildContext context) {
    final w = env.w;
    final a = env.entrance;

    // Weighted by minutes where the reader times sessions, else by count —
    // the same rule the personalities follow.
    final parts = w.daypartMinutes.values.any((v) => v > 0)
        ? w.daypartMinutes
        : w.daypartSessions;
    final partValues = [for (final i in kDaypartOrder) parts[i] ?? 0];
    final partMax = partValues.reduce(math.max);
    // The same peak the slide's colours were chosen by.
    final peakPart = w.peakDaypart ?? partValues.indexOf(partMax);

    final days = w.minutes > 0 ? w.weekdayMinutes : w.weekdaySessions;
    final dayValues = [
      for (final d in kAllWeekdaysMondayFirst) days[d] ?? 0,
    ];
    final dayMax = dayValues.reduce(math.max);
    final peakDay = kAllWeekdaysMondayFirst[dayValues.indexOf(dayMax)];

    Widget bars(
      List<int> values,
      int max,
      int peak,
      List<String> labels, {
      double delay = 0.2,
      Color? labelColor,
    }) =>
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                child: _MonthBar(
                  animation: a,
                  index: i,
                  fraction: max == 0 ? 0 : values[i] / max,
                  isPeak: i == peak,
                  isQuiet: false,
                  isOutside: false,
                  label: labels[i],
                  accent: palette.accent,
                  labelColor: labelColor,
                  delay: delay,
                ),
              ),
          ],
        );

    return SlideBody(
      children: [
        SlideEyebrow('When you read', entrance: a),
        const SizedBox(height: 14),
        Reveal(
          animation: a,
          start: 0.02,
          end: 0.4,
          child: Text('${_partsPlural[peakPart]}\nwere your time.',
              style: WrappedType.headline(context, size: 36)),
        ),
        const SizedBox(height: 10),
        Reveal(
          animation: a,
          start: 0.1,
          end: 0.5,
          child: Text(
            'Your reading most often began between ${_partHours[peakPart]}.',
            style: WrappedType.body(context),
          ),
        ),
        const SlideGap(36),
        // Both charts give way on a short screen rather than run off it;
        // weighted well above the gaps so they keep their full height
        // wherever there is room.
        Flexible(
          flex: 5,
          child: SizedBox(
            height: 160,
            // Without figures, like the drawing.
            child: ChartSemantics(
              label: describeChart(
                [
                  for (final (i, v) in partValues.indexed)
                    ChartPoint(kDaypartLabels[i], v),
                ],
                lead: 'By time of day',
                unit: 'part of the day',
              ),
              child: bars(partValues, partMax, peakPart, kDaypartLabels),
            ),
          ),
        ),
        const SlideGap(36),
        Reveal(
          animation: a,
          start: 0.5,
          end: 0.85,
          child: Text('${kWeekdayFull[peakDay]}s were your day.',
              style: WrappedType.title(context, size: 22)),
        ),
        const SizedBox(height: 14),
        Flexible(
          flex: 5,
          child: SizedBox(
            height: 96,
            child: ChartSemantics(
              label: describeChart(
                [
                  for (final (i, d) in kAllWeekdaysMondayFirst.indexed)
                    ChartPoint(kWeekdayFull[d]!, dayValues[i]),
                ],
                lead: 'By day of the week',
                unit: 'day',
              ),
              child: bars(
              dayValues,
              dayMax,
              dayValues.indexOf(dayMax),
              [for (final d in kAllWeekdaysMondayFirst) kWeekdayShort[d]!],
              // After its heading, which follows the first chart.
              delay: 0.55,
              // Down where the sky is lightest.
              labelColor: TimingSky.inkFor(w.peakDaypart ?? 2),
            ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String value;
  final String label;

  const _MiniStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: WrappedType.title(context, size: 24)),
          const SizedBox(height: 2),
          Text(label, style: WrappedType.caption(context)),
        ],
      ),
    );
  }
}

/// The whole year as a field of dots, one row per month, lit where a session
/// was logged — brighter the more was read that day, so a five-minute day
/// and a three-hour one don't look alike. Reads at a glance as "steady" or
/// "in bursts".
class _YearDots extends StatelessWidget {
  final SlideEnv env;
  final Color accent;

  const _YearDots({required this.env, required this.accent});

  @override
  Widget build(BuildContext context) {
    final w = env.w;
    final today = DateTime.now();
    final todayKey = DateTime(today.year, today.month, today.day);
    // Days before the first session fade like days still to come, so the
    // grid tells the same story as the "% of days since…" line above it.
    final firstDay = w.readingDays.isEmpty
        ? DateTime(w.year)
        : w.readingDays.reduce((a, b) => a.isBefore(b) ? a : b);
    final labelStyle = WrappedType.caption(context, alpha: 0.5)
        .copyWith(fontSize: 10, fontWeight: FontWeight.w700);
    final most = w.dayAmounts.values.fold(0, math.max);

    return LayoutBuilder(builder: (context, constraints) {
      const labelWidth = 16.0;
      final cell = (constraints.maxWidth - labelWidth) / 31;
      final dot = cell * 0.62;

      return Column(
        children: [
          for (var m = 1; m <= 12; m++)
            Reveal(
              animation: env.entrance,
              start: 0.2 + m * 0.025,
              end: 0.5 + m * 0.025,
              lift: 6,
              child: SizedBox(
                height: cell,
                child: Row(
                  children: [
                    SizedBox(
                      width: labelWidth,
                      child: Text(
                          DateFormat('MMMMM').format(DateTime(w.year, m)),
                          style: labelStyle),
                    ),
                    for (var d = 1; d <= 31; d++)
                      SizedBox(
                        width: cell,
                        child: Center(
                          child: _dot(w, m, d, dot, firstDay, todayKey, most),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }

  Widget _dot(YearWrapped w, int month, int day, double size, DateTime first,
      DateTime today, int most) {
    final date = DateTime(w.year, month, day);
    // DateTime rolls Feb 30 into March; such days don't exist here.
    if (date.month != month) return const SizedBox.shrink();
    final lit = w.readingDays.contains(date);
    final outside = date.isAfter(today) || date.isBefore(first);
    // Square-root, so light days still show and heavy ones stand out
    // without the rest going dim.
    final amount = w.dayAmounts[date] ?? 0;
    final strength =
        most <= 0 || amount <= 0 ? 1.0 : 0.35 + 0.65 * math.sqrt(amount / most);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: lit
            ? accent.withValues(alpha: strength)
            : Colors.white.withValues(alpha: outside ? 0.05 : 0.14),
      ),
    );
  }
}
