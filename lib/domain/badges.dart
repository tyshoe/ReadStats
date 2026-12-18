import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/domain/reading_stats.dart';

/// Visual rank of a milestone. Drives the medal color; purely cosmetic.
///
/// [fun] isn't a rank: it is the one rung of a one-off medal (see
/// [ReadingGoal.isOneOff]), earned once and for fun, in a colour of its own.
enum BadgeTier { bronze, silver, gold, platinum, fun }

/// One milestone within a goal: reach [threshold] to earn it.
class GoalTier {
  final num threshold;
  final String title;
  final BadgeTier tier;

  const GoalTier(this.threshold, this.title, this.tier);
}

/// A single, ever-progressing achievement (e.g. "Books"). A goal holds an
/// ascending ladder of [tiers]; the medal shows the highest tier reached and
/// the ring shows progress toward the next one. One medal per goal — no
/// duplicate medals for the same metric.
class ReadingGoal {
  final String id;
  final String label; // short, for the grid ("Books")
  final String title; // full, for the detail sheet ("Books finished")
  final IconData icon;
  final num Function(ReadingStats) measure;
  final List<GoalTier> tiers;
  final String Function(num)? _format;
  final String Function(num)? _formatShort;

  /// For a one-off, a line in its spirit for when it is earned ("The best
  /// chapters happen after dark."). Ladders say what the next rung costs
  /// instead.
  final String? blurb;

  const ReadingGoal({
    required this.id,
    required this.label,
    required this.title,
    required this.icon,
    required this.measure,
    required this.tiers,
    String Function(num)? format,
    String Function(num)? formatShort,
    this.blurb,
  })  : _format = format,
        _formatShort = formatShort;

  /// A medal earned once, for fun, rather than climbed: one rung, and no
  /// ladder to show. Its [title] says what earns it.
  bool get isOneOff => tiers.length == 1;

  /// Full value with unit ("8,000 pages", "40 hours") — for the one headline
  /// sentence users read to see what's left to the next tier.
  String formatValue(num v) =>
      _format?.call(v) ?? NumberFormat.decimalPattern().format(v);

  /// Bare number, scaled to the display unit ("8,000", "40"). Used where the
  /// unit is already implied — ladder rows and bar anchors — so the word isn't
  /// repeated into clutter on every line.
  String formatShortValue(num v) =>
      _formatShort?.call(v) ?? NumberFormat.decimalPattern().format(v);

  /// Index of the highest tier reached, or -1 if none yet.
  int achievedIndex(ReadingStats s) {
    final v = measure(s);
    var idx = -1;
    for (var i = 0; i < tiers.length; i++) {
      if (v >= tiers[i].threshold) {
        idx = i;
      } else {
        break;
      }
    }
    return idx;
  }

  GoalTier? highestTier(ReadingStats s) {
    final i = achievedIndex(s);
    return i >= 0 ? tiers[i] : null;
  }

  GoalTier? nextTier(ReadingStats s) {
    final n = achievedIndex(s) + 1;
    return n < tiers.length ? tiers[n] : null;
  }

  /// How much more of the metric is needed to reach the next tier, or null if
  /// every tier is already earned. Clamped at 0 so it never reads negative.
  num? remainingToNext(ReadingStats s) {
    final next = nextTier(s);
    if (next == null) return null;
    final r = next.threshold - measure(s);
    return r < 0 ? 0 : r;
  }

  bool isComplete(ReadingStats s) => achievedIndex(s) == tiers.length - 1;

  /// Progress (0–1) from the current tier's floor to the next tier.
  double progress(ReadingStats s) {
    final next = nextTier(s);
    if (next == null) return 1;
    final i = achievedIndex(s);
    final floor = i >= 0 ? tiers[i].threshold : 0;
    final span = next.threshold - floor;
    if (span <= 0) return 1;
    return ((measure(s) - floor) / span).clamp(0, 1).toDouble();
  }
}

/// Tier color, tuned for contrast on both light and dark surfaces.
Color badgeTierColor(BadgeTier tier) {
  switch (tier) {
    case BadgeTier.bronze:
      return const Color(0xFFC17C3A);
    case BadgeTier.silver:
      return const Color(0xFF7E8B9E); // steel silver — reads distinctly metallic
    case BadgeTier.gold:
      return const Color(0xFFD9A520);
    case BadgeTier.platinum:
      return const Color(0xFF3FB8C9);
    case BadgeTier.fun:
      return const Color(0xFFA77BDB); // playful violet — no metal, no rank
  }
}

String badgeTierLabel(BadgeTier tier) {
  switch (tier) {
    case BadgeTier.bronze:
      return 'Bronze';
    case BadgeTier.silver:
      return 'Silver';
    case BadgeTier.gold:
      return 'Gold';
    case BadgeTier.platinum:
      return 'Platinum';
    case BadgeTier.fun:
      return 'Just for fun';
  }
}

// Metric accessors (top-level so they can be used in the const goal list).
num _books(ReadingStats s) => s.booksFinished;
num _pages(ReadingStats s) => s.totalPagesRead;
num _minutes(ReadingStats s) => s.totalMinutes;
num _streak(ReadingStats s) => s.longestWeekStreak;
num _sessions(ReadingStats s) => s.totalSessions;
num _reviews(ReadingStats s) => s.reviewsWritten;
num _rated(ReadingStats s) => s.ratedCount;
num _audiobooks(ReadingStats s) => s.audiobooksFinished;
num _ebooks(ReadingStats s) => s.ebooksFinished;
num _physical(ReadingStats s) => s.physicalFinished;
num _maxBook(ReadingStats s) => s.maxBookPages;
num _maxSession(ReadingStats s) => s.maxSessionPages;
num _maxSessionMinutes(ReadingStats s) => s.maxSessionMinutes;
num _maxPph(ReadingStats s) => s.maxSessionPph;
num _authors(ReadingStats s) => s.authorsRead;
num _rereads(ReadingStats s) => s.rereadsFinished;
num _lateNights(ReadingStats s) => s.lateNights;
num _earlyStarts(ReadingStats s) => s.earlyStarts;
num _setDown(ReadingStats s) => s.booksSetDown;

String _asHours(num minutes) {
  final h = (minutes / 60).round();
  return '$h hour${h == 1 ? '' : 's'}';
}

String _asWeeks(num n) => '${n.toInt()} week${n == 1 ? '' : 's'}';
String _asPages(num n) =>
    '${NumberFormat.decimalPattern().format(n)} pages';
String _asMinutes(num n) => '${n.toInt()} minute${n == 1 ? '' : 's'}';
String _asPph(num n) => '${n.toInt()} pages/hr';

/// Whole hours as a bare number (no unit) — minutes scaled to hours.
String _hoursShort(num minutes) =>
    NumberFormat.decimalPattern().format((minutes / 60).round());

/// Formatter for count-based goals: "1 book", "25 books" — keeps the unit on
/// the value so the badge copy reads as a complete thought everywhere.
String Function(num) _count(String noun) => (n) =>
    '${NumberFormat.decimalPattern().format(n)} $noun${n == 1 ? '' : 's'}';

/// The catalogue of goals — one medal each.
final List<ReadingGoal> kGoals = [
  ReadingGoal(
    id: 'books',
    label: 'Books',
    title: 'Books finished',
    icon: Icons.local_library_rounded,
    measure: _books,
    format: _count('book'),
    tiers: const [
      GoalTier(5, 'High Five', BadgeTier.bronze),
      GoalTier(25, 'Bookworm', BadgeTier.silver),
      GoalTier(75, 'Bibliophile', BadgeTier.gold),
      GoalTier(200, 'Library Legend', BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'physical',
    label: 'Physical',
    title: 'Physical books finished',
    icon: Icons.auto_stories_rounded,
    measure: _physical,
    format: _count('book'),
    tiers: const [
      GoalTier(3, 'Hands On', BadgeTier.bronze),
      GoalTier(10, 'Shelf Builder', BadgeTier.silver),
      GoalTier(25, 'Paper Purist', BadgeTier.gold),
      GoalTier(50, 'Library Keeper', BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'ebooks',
    label: 'Ebook',
    title: 'Ebooks finished',
    icon: Icons.tablet_android_rounded,
    measure: _ebooks,
    format: _count('ebook'),
    tiers: const [
      GoalTier(3, 'Going Digital', BadgeTier.bronze),
      GoalTier(10, 'Screen Reader', BadgeTier.silver),
      GoalTier(25, 'Pixel Bookworm', BadgeTier.gold),
      GoalTier(50, 'Digital Devourer', BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'audiobooks',
    label: 'Audio',
    title: 'Audiobooks finished',
    icon: Icons.headphones_rounded,
    measure: _audiobooks,
    format: _count('audiobook'),
    tiers: const [
      GoalTier(3, 'Listener', BadgeTier.bronze),
      GoalTier(10, 'Audiophile', BadgeTier.silver),
      GoalTier(25, 'Devoted Listener', BadgeTier.gold),
      GoalTier(50, 'Audio Scholar', BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'time',
    label: 'Time',
    title: 'Time spent reading',
    icon: Icons.schedule_rounded,
    measure: _minutes,
    format: _asHours,
    formatShort: _hoursShort,
    tiers: const [
      GoalTier(600, 'Clocking In', BadgeTier.bronze),
      GoalTier(3000, 'Dedicated', BadgeTier.silver),
      GoalTier(9000, 'Time Well Spent', BadgeTier.gold),
      GoalTier(30000, 'Eternal Reader', BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'sessions',
    label: 'Sessions',
    title: 'Sessions logged',
    icon: Icons.event_repeat_rounded,
    measure: _sessions,
    format: _count('session'),
    tiers: const [
      GoalTier(10, 'Routine', BadgeTier.bronze),
      GoalTier(100, 'Consistent', BadgeTier.silver),
      GoalTier(500, 'Devoted', BadgeTier.gold),
      GoalTier(1500, 'Unstoppable', BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'pages',
    label: 'Pages',
    title: 'Pages read',
    icon: Icons.menu_book_rounded,
    measure: _pages,
    format: _asPages,
    tiers: const [
      GoalTier(1000, 'Page Turner', BadgeTier.bronze),
      GoalTier(10000, 'Paper Trail', BadgeTier.silver),
      GoalTier(50000, 'Page Master', BadgeTier.gold),
      GoalTier(100000, 'Ink Ocean', BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'streak',
    label: 'Streak',
    title: 'Longest weekly streak',
    icon: Icons.local_fire_department_rounded,
    measure: _streak,
    format: _asWeeks,
    tiers: const [
      GoalTier(2, 'Fortnight', BadgeTier.bronze),
      GoalTier(4, 'Monthly Habit', BadgeTier.silver),
      GoalTier(12, 'Quarter Master', BadgeTier.gold),
      GoalTier(52, 'Year-Round Reader', BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'ratings',
    label: 'Ratings',
    title: 'Books rated',
    icon: Icons.star_rounded,
    measure: _rated,
    format: _count('rating'),
    tiers: const [
      GoalTier(10, 'Taste Maker', BadgeTier.bronze),
      GoalTier(50, 'The Judge', BadgeTier.silver),
      GoalTier(100, 'Connoisseur', BadgeTier.gold),
      GoalTier(200, 'Curator', BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'reviews',
    label: 'Reviews',
    title: 'Reviews written',
    icon: Icons.rate_review_rounded,
    measure: _reviews,
    format: _count('review'),
    tiers: const [
      GoalTier(1, 'First Take', BadgeTier.bronze),
      GoalTier(10, 'Reviewer', BadgeTier.silver),
      GoalTier(25, 'Critic', BadgeTier.gold),
      GoalTier(50, 'Literary Voice', BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'big_book',
    label: 'Big Book',
    title: 'Longest book finished',
    icon: Icons.menu_book_outlined,
    measure: _maxBook,
    format: _asPages,
    tiers: const [
      GoalTier(400, 'Chunky Read', BadgeTier.bronze),
      GoalTier(600, 'Doorstopper', BadgeTier.silver),
      GoalTier(900, 'Epic', BadgeTier.gold),
      GoalTier(1200, 'Tome Conqueror', BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'power_session',
    label: 'Big Session',
    title: 'Most pages in one session',
    icon: Icons.bolt_rounded,
    measure: _maxSession,
    format: _asPages,
    tiers: const [
      GoalTier(50, 'In the Zone', BadgeTier.bronze),
      GoalTier(100, 'Power Reader', BadgeTier.silver),
      GoalTier(200, 'Binge Reader', BadgeTier.gold),
      GoalTier(300, 'Page Devourer', BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'long_session',
    label: 'Sitting',
    title: 'Longest single session',
    icon: Icons.timer_rounded,
    measure: _maxSessionMinutes,
    format: _asMinutes,
    tiers: const [
      GoalTier(30, 'Settled In', BadgeTier.bronze),
      GoalTier(60, 'Deep Focus', BadgeTier.silver),
      GoalTier(120, 'Marathon Sitting', BadgeTier.gold),
      GoalTier(240, 'Iron Reader', BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'speed',
    label: 'Speed',
    title: 'Fastest reading pace',
    icon: Icons.speed_rounded,
    measure: _maxPph,
    format: _asPph,
    tiers: const [
      GoalTier(30, 'Steady', BadgeTier.bronze),
      GoalTier(50, 'Brisk', BadgeTier.silver),
      GoalTier(70, 'Swift', BadgeTier.gold),
      GoalTier(100, 'Speed Reader', BadgeTier.platinum),
    ],
  ),
  // Breadth: the one ladder more of the same author doesn't climb.
  ReadingGoal(
    id: 'authors',
    label: 'Authors',
    title: 'Different authors read',
    icon: Icons.groups_rounded,
    measure: _authors,
    format: _count('author'),
    tiers: const [
      GoalTier(10, 'Getting Around', BadgeTier.bronze),
      GoalTier(25, 'Well Traveled', BadgeTier.silver),
      GoalTier(60, 'Wide Reader', BadgeTier.gold),
      GoalTier(120, "Who's Who", BadgeTier.platinum),
    ],
  ),
  ReadingGoal(
    id: 'rereads',
    label: 'Rereads',
    title: 'Rereads finished',
    icon: Icons.replay_rounded,
    measure: _rereads,
    format: _count('reread'),
    tiers: const [
      GoalTier(1, 'Return Visit', BadgeTier.bronze),
      GoalTier(3, 'Old Friends', BadgeTier.silver),
      GoalTier(10, 'Comfort Reader', BadgeTier.gold),
      GoalTier(25, 'Worn Spines', BadgeTier.platinum),
    ],
  ),
  // One-offs, for fun: earned once, no ladder. Kept last so the wall of
  // ladders reads first, and shown under their own heading.
  ReadingGoal(
    id: 'night_owl',
    label: 'Night Owl',
    title: 'Read past midnight',
    icon: Icons.bedtime_rounded,
    measure: _lateNights,
    format: _count('late night'),
    blurb: 'The best chapters happen after dark.',
    tiers: const [GoalTier(1, 'Night Owl', BadgeTier.fun)],
  ),
  ReadingGoal(
    id: 'early_bird',
    label: 'Early Bird',
    title: 'Read before 6am',
    icon: Icons.wb_twilight_rounded,
    measure: _earlyStarts,
    format: _count('early start'),
    blurb: 'Reading before the rest of the world wakes up.',
    tiers: const [GoalTier(1, 'Early Bird', BadgeTier.fun)],
  ),
  ReadingGoal(
    id: 'set_down',
    label: 'DNF',
    title: 'Gave up on a book',
    icon: Icons.waving_hand_rounded,
    measure: _setDown,
    format: _count('book set down'),
    blurb: "Life's too short for books you aren't enjoying.",
    tiers: const [GoalTier(1, "Life's Too Short", BadgeTier.fun)],
  ),
];

/// Rungs across every ladder — the denominator for the lifetime header. The
/// one-offs are left out: they keep a count of their own.
int get totalMilestones =>
    kGoals.where((g) => !g.isOneOff).fold(0, (sum, g) => sum + g.tiers.length);

/// Rungs reached so far across every ladder.
int earnedMilestones(ReadingStats s) => kGoals
    .where((g) => !g.isOneOff)
    .fold(0, (sum, g) => sum + (g.achievedIndex(s) + 1));
