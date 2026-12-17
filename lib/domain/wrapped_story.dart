import 'package:intl/intl.dart';

import 'package:read_stats/data/utils/reading_clock.dart';
import 'package:read_stats/domain/year_wrapped.dart';

/// The slides Wrapped can tell, in the order they are told.
enum WrappedSlide {
  intro,
  numbers,
  shape,
  rhythm,
  timing,
  bigBooks,
  mostTime,
  byRating,
  bookOfYear,
  people,
  formats,
  personality,
  discoveries,
  finale;

  /// Whether the slide offers a share button, and is on the share page. Left
  /// out are Big books, which is Most time's design and often its book, and
  /// Formats, which says little to anyone but the reader.
  bool get isShareable => switch (this) {
        WrappedSlide.intro ||
        WrappedSlide.numbers ||
        WrappedSlide.shape ||
        WrappedSlide.rhythm ||
        WrappedSlide.timing ||
        WrappedSlide.mostTime ||
        WrappedSlide.byRating ||
        WrappedSlide.bookOfYear ||
        WrappedSlide.people ||
        WrappedSlide.personality ||
        WrappedSlide.discoveries ||
        WrappedSlide.finale =>
          true,
        _ => false,
      };

  /// Short name for the jump-to strip on the finale.
  String get label => switch (this) {
        WrappedSlide.intro => 'Intro',
        WrappedSlide.numbers => 'Numbers',
        WrappedSlide.shape => 'Your year',
        WrappedSlide.rhythm => 'Rhythm',
        WrappedSlide.timing => 'When you read',
        WrappedSlide.bigBooks => 'Big books',
        WrappedSlide.mostTime => 'Most time',
        WrappedSlide.bookOfYear => 'Top books',
        WrappedSlide.byRating => 'By rating',
        WrappedSlide.people => 'Authors',
        WrappedSlide.formats => 'Formats',
        WrappedSlide.personality => 'Personality',
        WrappedSlide.discoveries => 'Discoveries',
        WrappedSlide.finale => 'Summary',
      };
}

/// One "did you know" line on the discoveries slide.
class WrappedFact {
  /// The figure, set large: "3h 40m", "2 days", "+0.8★".
  final String value;

  /// What it is: "Your biggest day".
  final String label;

  /// What it refers to: "Saturday, March 14".
  final String detail;

  /// The number behind [value], for counting up to it; with [format], which
  /// turns any count along the way into [value]'s form. Null for a figure
  /// that isn't a count, like a time of day.
  final int? amount;
  final String Function(int)? format;

  const WrappedFact({
    required this.value,
    required this.label,
    required this.detail,
    this.amount,
    this.format,
  });

  /// A fact whose figure is [amount] as [format] prints it.
  WrappedFact.counted({
    required int this.amount,
    required String Function(int) this.format,
    required this.label,
    required this.detail,
  }) : value = format(amount);
}

/// How this year compares with the one before, for the numbers slide.
class WrappedComparison {
  /// "42% more reading time than 2024."
  final String text;

  /// Whether this year came out ahead, for the arrow beside the line.
  final bool up;

  const WrappedComparison(this.text, {required this.up});
}

/// Decides which slides a year has earned, and gathers its discoveries.
///
/// Every condition lives here rather than in the widgets, so a slide is never
/// built only to discover it has nothing to say.
class WrappedStory {
  final YearWrapped wrapped;
  final List<WrappedSlide> slides;
  final List<WrappedFact> facts;

  /// Against the previous year. Null when that year has nothing to compare.
  final WrappedComparison? vsLastYear;

  const WrappedStory._(this.wrapped, this.slides, this.facts, this.vsLastYear);

  /// [previous] is the year before [w], for the comparison on the numbers
  /// slide.
  factory WrappedStory.of(YearWrapped w, {YearWrapped? previous}) {
    // Ten sessions with a real start time before the hours mean anything —
    // the same bar the time-of-day personalities use.
    final hasTiming = w.clockedSessions >= 10;
    // The timing slide names the reader's day of the week itself, so the
    // discoveries don't repeat it.
    final facts = _discoveries(w, skipWeekday: hasTiming);
    final slides = <WrappedSlide>[
      WrappedSlide.intro,
      if (w.sessions > 0 && (w.minutes > 0 || w.displayPages > 0))
        WrappedSlide.numbers,
      // A year needs a few months in it before it has a shape to show.
      if (w.peakMonth != null && w.activeMonths >= 3) WrappedSlide.shape,
      if (w.activeDays >= 5) WrappedSlide.rhythm,
      if (hasTiming) WrappedSlide.timing,
      // Print and ebooks by pages, then every book by the time spent with
      // it, whatever the format — a slide each, given two to compare.
      if (w.booksByLength.length >= 2) WrappedSlide.bigBooks,
      if (w.booksByTime.length >= 2) WrappedSlide.mostTime,
      // Every book by its stars, then the one: the year's best lands last.
      // Worth a slide once there are a few ratings across more than one star.
      if (w.ratedBooks.length >= 3 && w.ratingSections.length >= 2)
        WrappedSlide.byRating,
      if (w.finished.isNotEmpty) WrappedSlide.bookOfYear,
      if (w.topAuthor != null || w.topNarrator != null) WrappedSlide.people,
      if (w.booksFinished >= 3 && w.formatCounts.length >= 2)
        WrappedSlide.formats,
      if (w.personality != null) WrappedSlide.personality,
      if (facts.isNotEmpty) WrappedSlide.discoveries,
      WrappedSlide.finale,
    ];
    return WrappedStory._(
        w, List.unmodifiable(slides), facts, _compare(w, previous));
  }

  /// One line against last year, in the year's own unit: time when both
  /// years have it, else pages, else books finished. A year still running
  /// is only compared once it has pulled ahead — "less than last year" in
  /// December is a verdict on a year that isn't over.
  static WrappedComparison? _compare(YearWrapped w, YearWrapped? prev) {
    // A previous year needs a few months of reading to be a fair yardstick:
    // against a first year begun in December, any year looks like "11×".
    if (prev == null || prev.isEmpty || prev.activeMonths < 3) return null;
    final soFar = w.isInProgress ? 'Already ' : '';
    final than = 'than ${prev.year}.';

    if (w.booksFinished > 0 &&
        prev.booksFinished > 0 &&
        (w.minutes == 0 || prev.minutes == 0) &&
        (w.pages == 0 || prev.pages == 0)) {
      final diff = w.booksFinished - prev.booksFinished;
      if (diff == 0) {
        return WrappedComparison(
            'As many books as ${prev.year} — ${prev.booksFinished}.',
            up: true);
      }
      if (diff < 0 && w.isInProgress) return null;
      final n = YearWrapped.plural(diff.abs(), 'book');
      return WrappedComparison(
          '$soFar$n ${diff > 0 ? 'more' : 'fewer'} $than',
          up: diff > 0);
    }

    final (int cur, int old, String unit) = w.minutes > 0 && prev.minutes > 0
        ? (w.minutes, prev.minutes, 'reading time')
        : (w.pages, prev.pages, 'pages');
    if (cur == 0 || old == 0) return null;

    final ratio = cur / old;
    if (ratio < 1 && w.isInProgress) return null;
    if ((ratio - 1).abs() < 0.05) {
      return WrappedComparison('Right in step with ${prev.year}.', up: true);
    }
    if (ratio >= 2) {
      return WrappedComparison(
          '$soFar${ratio.toStringAsFixed(1)}× your ${prev.year} $unit.',
          up: true);
    }
    final pct = ((ratio - 1).abs() * 100).round();
    return ratio > 1
        ? WrappedComparison('$soFar$pct% more $unit $than', up: true)
        : WrappedComparison('$pct% less $unit $than', up: false);
  }

  /// Minutes and pages are amounts worth comparing day to day or month to
  /// month; counts of sessions or books are too small to make a "3×" mean much.
  static bool _isAmount(WrappedMeasure m) =>
      m == WrappedMeasure.minutes || m == WrappedMeasure.pages;

  /// Up to three facts, in order of how surprising they tend to be. Each one
  /// has its own bar to clear; one that doesn't is simply not offered.
  static List<WrappedFact> _discoveries(YearWrapped w,
      {bool skipWeekday = false}) {
    final facts = <WrappedFact>[];
    final measure = w.primaryMeasure;

    // In order of interest; the slide shows the first four that apply.
    String clock(DateTime at) =>
        DateFormat('h:mma').format(at).toLowerCase();
    String? titleOf(WrappedMoment m) {
      final t = m.book?.title;
      return t == null || t.isEmpty ? null : t;
    }

    final best = w.bestDay;
    final showBest = best != null && w.activeDays >= 5 && _isAmount(measure);
    if (showBest) {
      facts.add(WrappedFact.counted(
        amount: best.value,
        format: (v) => w.formatMeasure(measure, v),
        label: 'Your biggest day',
        detail: DateFormat('EEEE, MMMM d').format(best.date),
      ));
    }

    // A book old enough that its age is the point.
    final oldest = w.oldestRead;
    if (oldest != null && w.year - oldest.firstPublished! >= 30) {
      facts.add(WrappedFact.counted(
        amount: w.year - oldest.firstPublished!,
        format: (v) => '$v years',
        label: 'Your oldest read',
        detail: '${oldest.title}, first out in ${oldest.firstPublished}',
      ));
    }

    // Past eleven at night, or before half six in the morning — the hours
    // that say something about a reader.
    final night = w.latestNight;
    final morning = w.earliestMorning;
    if (night != null && night.value >= 23 * 60) {
      final title = titleOf(night);
      facts.add(WrappedFact(
        value: clock(night.date),
        label: 'Your latest night',
        detail: [?title, DateFormat('MMMM d').format(night.date)].join(' · '),
      ));
    } else if (morning != null && morning.value < 6 * 60 + 30) {
      final title = titleOf(morning);
      facts.add(WrappedFact(
        value: clock(morning.date),
        label: 'Your earliest start',
        detail: [?title, DateFormat('MMMM d').format(morning.date)].join(' · '),
      ));
    }

    final fastest = w.fastestFinish;
    if (fastest != null) {
      final days = fastest.daysToFinish!;
      facts.add(WrappedFact.counted(
        amount: days,
        format: (v) => v == 1 ? '1 day' : '$v days',
        label: 'Your fastest finish',
        detail: fastest.title,
      ));
    }

    // Usually the biggest day was the longest sitting's day, which would
    // say the same thing twice; then the sitting is left out.
    final longest = w.longestSession;
    if (longest != null &&
        w.timedSessions >= 3 &&
        longest.value >= 30 &&
        !(showBest &&
            best.date.year == longest.date.year &&
            best.date.month == longest.date.month &&
            best.date.day == longest.date.day)) {
      final title = titleOf(longest);
      facts.add(WrappedFact.counted(
        amount: longest.value,
        format: YearWrapped.formatMinutes,
        label: 'Your longest sitting',
        detail: title == null
            ? DateFormat('MMMM d').format(longest.date)
            : 'with $title',
      ));
    }

    // A real gap, two weeks or more, told by how reading came back.
    final gap = w.longestBreak;
    if (gap != null && gap.days >= 14) {
      facts.add(WrappedFact.counted(
        amount: gap.days,
        format: (v) => '$v days',
        label: 'Your longest break',
        detail: 'Back to it on ${DateFormat('MMMM d').format(gap.to)}',
      ));
    }

    // Two or more, so it reads as a widening of taste rather than one book.
    // Left to the authors slide when the year has one: it says it there.
    final fresh = w.newAuthors;
    final hasPeople = w.topAuthor != null || w.topNarrator != null;
    if (fresh != null && fresh >= 2 && !hasPeople) {
      facts.add(WrappedFact.counted(
        amount: fresh,
        format: YearWrapped.formatNumber,
        label: 'Authors new to you',
        detail: 'You’d never finished one of their books before ${w.year}.',
      ));
    }

    // Ratings are told on the By rating slide.

    // A weekday that took a clear lion's share: a seventh of the week is 14%.
    if (!skipWeekday && w.sessions >= 10) {
      final source = w.minutes > 0 ? w.weekdayMinutes : w.weekdaySessions;
      final total = source.values.fold(0, (a, b) => a + b);
      final peak = peakBucket(source, kAllWeekdaysMondayFirst);
      if (peak != null && total > 0) {
        final share = (source[peak] ?? 0) / total;
        if (share >= 0.22) {
          facts.add(WrappedFact.counted(
            amount: (share * 100).round(),
            format: (v) => '$v%',
            label: '${kWeekdayFull[peak]}s were your day',
            detail: w.minutes > 0
                ? 'of all your reading time'
                : 'of all your sessions',
          ));
        }
      }
    }

    final peak = w.peakMonth;
    final quiet = w.quietestMonth;
    if (peak != null && quiet != null && _isAmount(measure)) {
      final values = w.byMonth(measure);
      final high = values[peak - 1];
      final low = values[quiet - 1];
      if (low > 0 && high / low >= 2) {
        facts.add(WrappedFact.counted(
          amount: (high / low).round(),
          format: (v) => '$v×',
          label: '${w.monthName(peak)} out-read ${w.monthName(quiet)}',
          detail: '${w.formatMeasure(measure, high)} against '
              '${w.formatMeasure(measure, low)}',
        ));
      }
    }

    return facts.take(4).toList(growable: false);
  }
}

/// Monday-first, so a tie between days goes to the earlier one in the week.
const List<int> kAllWeekdaysMondayFirst = [
  DateTime.monday,
  DateTime.tuesday,
  DateTime.wednesday,
  DateTime.thursday,
  DateTime.friday,
  DateTime.saturday,
  DateTime.sunday,
];
