import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/read_state.dart';
import 'package:read_stats/data/utils/reading_clock.dart';
import 'package:read_stats/domain/reader_personality.dart';
import 'package:read_stats/domain/reading_stats.dart';

/// How a book was read. Paperback and hardback are one thing here — the
/// question Wrapped asks is "page, screen or voice", not which binding.
enum WrappedFormat { physical, ebook, audio }

/// Which unit a reader's year is best told in. Sessions carry minutes and pages
/// optionally, so a reader who only ever logs pages has no time to chart, and a
/// timer-only reader has no pages — the story follows what was recorded.
///
/// [books] is for a year logged only by finishing books, with no sessions.
enum WrappedMeasure { minutes, pages, sessions, books }

/// Why a book was named book of the year. Shown on the slide, so the choice is
/// never a mystery and never pretends to more than the data says.
enum BookOfYearReason { chosen, favorite, topRated, onlyBook }

/// A book as Wrapped sees it: the row, plus what happened to it this year.
class WrappedBook {
  final int id;
  final String title;
  final String author;
  final String? narrator;

  /// 0 when unrated.
  final double rating;
  final bool isFavorite;
  final String? coverPath;
  final int? coverShape;

  /// 0 when the page count is unknown.
  final int pages;

  /// An audiobook's length in minutes; 0 when unknown or not an audiobook.
  final int durationMinutes;
  final WrappedFormat format;

  /// Null for a book read this year but not finished in it.
  final DateTime? finishedAt;
  final DateTime? startedAt;

  /// Session totals for this book inside the recapped year only.
  final int minutes;
  final int pagesRead;
  final int sessionCount;

  /// The year the work first came out, when known — not this edition's.
  final int? firstPublished;

  /// How many times it was read to the end in the year: 2 for a book
  /// finished and finished again, listed once and counted twice. 0 for one
  /// read in the year but not finished in it.
  final int timesFinished;

  const WrappedBook({
    required this.id,
    required this.title,
    required this.author,
    required this.narrator,
    required this.rating,
    required this.isFavorite,
    required this.coverPath,
    required this.coverShape,
    required this.pages,
    this.durationMinutes = 0,
    required this.format,
    required this.finishedAt,
    required this.startedAt,
    required this.minutes,
    required this.pagesRead,
    required this.sessionCount,
    this.firstPublished,
    this.timesFinished = 1,
  });

  bool get hasCover => coverPath != null && coverPath!.isNotEmpty;
  bool get isRated => rating > 0;

  /// Calendar days from start to finish, counting both ends — a book begun and
  /// finished on the same day took one day. Null when either date is missing
  /// or they are the wrong way round.
  int? get daysToFinish {
    final start = startedAt;
    final end = finishedAt;
    if (start == null || end == null) return null;
    final days = _epochDay(end) - _epochDay(start);
    if (days < 0) return null;
    return days + 1;
  }
}

/// A day-precise moment worth naming: when, how much, and in which book.
class WrappedMoment {
  final DateTime date;
  final int value;
  final WrappedBook? book;

  const WrappedMoment({required this.date, required this.value, this.book});
}

/// One calendar year of reading, worked out from the book and session maps the
/// app already keeps in memory — the same rows the monthly recap reads.
///
/// The rules for what belongs to the year:
///
/// * A book counts as finished in the year its finish date falls in, by the
///   rule every count of finished books shares (see [ReadState]) — so not on
///   the Unfinished shelf: the book form lets a did-not-finish keep a finish
///   date, and that is not a completion.
/// * A session belongs to the year its start time falls in.
/// * Pages and minutes come from sessions. A book marked finished without any
///   sessions adds a book, not pages — see [displayPages] for the fallback.
///
/// Nothing is stored. Wrapped is recomputed from the rows each time it opens,
/// so an edit made in February to a December session is reflected.
class YearWrapped {
  final int year;

  /// True while [year] is the current year — the figures are a running total.
  final bool isInProgress;

  final int minutes;
  final int sessions;
  final int pages;

  /// Books finished in the year, oldest finish first.
  final List<WrappedBook> finished;

  /// Every book with a session in the year, finished or not.
  final List<WrappedBook> booksRead;

  /// Index 0 is January. Sessions-derived except [booksByMonth].
  final List<int> minutesByMonth;
  final List<int> pagesByMonth;
  final List<int> sessionsByMonth;
  final List<int> booksByMonth;

  final int activeDays;

  /// Every day with a session, at midnight local time.
  final Set<DateTime> readingDays;

  /// How much was read each day with a session, in [primaryMeasure]'s unit
  /// as [bestDay] counts it — for shading the year's days by amount.
  final Map<DateTime, int> dayAmounts;
  final int longestStreak;
  final DateTime? longestStreakStart;

  /// Distinct weeks (Sunday to Saturday) with a session, and how many weeks there
  /// were to read in — from the first session of the year to its end (or to
  /// today, for a year still running).
  final int activeWeeks;
  final int weeksSpanned;

  final WrappedMoment? longestSession;

  /// The session that began latest into the night (10pm–5am), [value] in
  /// minutes past the evening's midnight-less clock: 22:30 is 1350, 1:10am
  /// is 1510. Null without one, or without real clock times.
  final WrappedMoment? latestNight;

  /// The session that began earliest in the morning (5am–8am), [value] in
  /// minutes past midnight. Null without one.
  final WrappedMoment? earliestMorning;

  /// The day with the most of [primaryMeasure] in it.
  final WrappedMoment? bestDay;

  /// Keyed DateTime.monday..sunday.
  final Map<int, int> weekdayMinutes;
  final Map<int, int> weekdaySessions;

  /// Keyed by daypart index (see reading_clock.dart). Only sessions that carry
  /// a real start time — a midnight stamp is an import with no clock.
  final Map<int, int> daypartMinutes;
  final Map<int, int> daypartSessions;
  final int clockedSessions;

  /// Sessions with a duration.
  final int timedSessions;

  /// Pages and minutes from sessions on non-audiobooks where both were logged,
  /// which is the only honest basis for a reading speed.
  final int speedPages;
  final int speedMinutes;

  /// Authors finished for the first time this year — nothing of theirs was
  /// finished in an earlier year. Null when no earlier year has a finished
  /// book, since for a first year every author would be "new".
  final int? newAuthors;

  /// The book the reader named their book of the year themselves, if they
  /// did. Ignored when it is no longer among [finished] — deleted, or moved
  /// to another year — so the automatic pick takes over again.
  final int? chosenBookId;

  /// The year's ranked top books (Profile → Top books), best first, kept to
  /// the books finished in it. Empty when the reader hasn't ranked the year.
  final List<WrappedBook> topRanked;

  const YearWrapped({
    required this.year,
    required this.isInProgress,
    required this.minutes,
    required this.sessions,
    required this.pages,
    required this.finished,
    required this.booksRead,
    required this.minutesByMonth,
    required this.pagesByMonth,
    required this.sessionsByMonth,
    required this.booksByMonth,
    required this.activeDays,
    required this.readingDays,
    this.dayAmounts = const {},
    required this.longestStreak,
    required this.longestStreakStart,
    required this.activeWeeks,
    required this.weeksSpanned,
    required this.longestSession,
    this.latestNight,
    this.earliestMorning,
    required this.bestDay,
    required this.weekdayMinutes,
    required this.weekdaySessions,
    required this.daypartMinutes,
    required this.daypartSessions,
    required this.clockedSessions,
    required this.timedSessions,
    required this.speedPages,
    required this.speedMinutes,
    required this.newAuthors,
    this.chosenBookId,
    this.topRanked = const [],
  });

  // ── availability ───────────────────────────────────────────────────────────

  /// The current year's Wrapped opens on December 1st; every earlier year is
  /// always there. Before December the newest available year is last year.
  static bool isYearUnlocked(int year, {DateTime? now}) {
    final today = now ?? DateTime.now();
    if (year < today.year) return true;
    return year == today.year && today.month == 12;
  }

  /// Years with any reading in them that are unlocked, newest first.
  static List<int> availableYears({
    required List<Map<String, dynamic>> books,
    required List<Map<String, dynamic>> sessions,
    DateTime? now,
  }) {
    final years = <int>{};
    for (final s in sessions) {
      final d = _asDate(s['date']);
      if (d != null) years.add(d.year);
    }
    for (final b in books) {
      years.addAll(ReadState.completedDates(b).map((d) => d.year));
    }
    return years.where((y) => isYearUnlocked(y, now: now)).toList()
      ..sort((a, b) => b.compareTo(a));
  }

  /// The year Wrapped is "about" right now: this year in December, otherwise
  /// last year.
  static int featuredYear({DateTime? now}) {
    final today = now ?? DateTime.now();
    return today.month == 12 ? today.year : today.year - 1;
  }

  // ── derived ────────────────────────────────────────────────────────────────

  bool get isEmpty => sessions == 0 && finished.isEmpty;

  /// Every read finished in the year: a book finished twice counts twice.
  int get booksFinished =>
      finished.fold(0, (sum, b) => sum + b.timesFinished);

  /// Pages across the year's finished reads, for the reader who logs books
  /// but not sessions. Never added to [pages] — they are different figures.
  int get finishedBookPages => finished.fold(
      0, (sum, b) => sum + (b.pages > 0 ? b.pages * b.timesFinished : 0));

  /// Session pages when there are any, else the finished books' page counts.
  /// [pagesAreFromBooks] says which, so the label can be honest about it.
  int get displayPages => pages > 0 ? pages : finishedBookPages;
  bool get pagesAreFromBooks => pages == 0 && finishedBookPages > 0;

  WrappedMeasure get primaryMeasure {
    if (minutes > 0) return WrappedMeasure.minutes;
    if (pages > 0) return WrappedMeasure.pages;
    if (sessions > 0) return WrappedMeasure.sessions;
    return WrappedMeasure.books;
  }

  List<int> byMonth(WrappedMeasure measure) => switch (measure) {
        WrappedMeasure.minutes => minutesByMonth,
        WrappedMeasure.pages => pagesByMonth,
        WrappedMeasure.sessions => sessionsByMonth,
        WrappedMeasure.books => booksByMonth,
      };

  /// Days the year has had so far — all of it, once it is over.
  int get daysElapsed {
    final start = DateTime.utc(year, 1, 1);
    final end = isInProgress
        ? DateTime.now()
        : DateTime(year, 12, 31);
    return _epochDay(end) - _epochDay(start) + 1;
  }

  /// The last month whose numbers are final. A month still being read can't be
  /// anyone's quietest.
  int get lastCompleteMonth => isInProgress ? DateTime.now().month - 1 : 12;

  /// The month reading started in this year, 1-based. Null for an empty year.
  int? get firstActiveMonth {
    for (var m = 0; m < 12; m++) {
      if (sessionsByMonth[m] > 0 || booksByMonth[m] > 0) return m + 1;
    }
    return null;
  }

  /// The month with the most of [primaryMeasure], 1-based. Ties go to the
  /// earlier month, so the answer is stable.
  int? get peakMonth {
    final values = byMonth(primaryMeasure);
    int? best;
    for (var m = 0; m < 12; m++) {
      if (values[m] > 0 && (best == null || values[m] > values[best - 1])) {
        best = m + 1;
      }
    }
    return best;
  }

  /// The month with the least reading, among the finished months since this
  /// year's reading began — someone who started in June didn't have a quiet
  /// February, they weren't here yet. Needs three months to compare.
  int? get quietestMonth {
    final first = firstActiveMonth;
    final last = lastCompleteMonth;
    final peak = peakMonth;
    if (first == null || peak == null || last - first + 1 < 3) return null;
    final values = byMonth(primaryMeasure);
    int? quiet;
    for (var m = first; m <= last; m++) {
      if (quiet == null || values[m - 1] < values[quiet - 1]) quiet = m;
    }
    return quiet == peak ? null : quiet;
  }

  /// The part of the day that held the most reading, as an index into
  /// kDaypartLabels: weighted by minutes where sessions are timed, else by
  /// count — the same rule the personalities follow. Ties go to the earlier
  /// part. Null with no clocked sessions.
  int? get peakDaypart {
    final parts = daypartMinutes.values.any((v) => v > 0)
        ? daypartMinutes
        : daypartSessions;
    int? best;
    for (final i in kDaypartOrder) {
      final v = parts[i] ?? 0;
      if (v > 0 && (best == null || v > (parts[best] ?? 0))) best = i;
    }
    return best;
  }

  int get activeMonths =>
      List.generate(12, (m) => sessionsByMonth[m] > 0 || booksByMonth[m] > 0)
          .where((v) => v)
          .length;

  int get avgSessionMinutes {
    if (timedSessions == 0) return 0;
    return (minutes / timedSessions).round();
  }

  /// Pages per hour across sessions where both were logged on a printed or
  /// ebook — audiobooks have no pages to turn.
  int get pagesPerHour =>
      speedMinutes == 0 ? 0 : (speedPages * 60 / speedMinutes).round();

  Map<WrappedFormat, int> get formatCounts {
    final counts = <WrappedFormat, int>{};
    for (final b in finished) {
      counts[b.format] = (counts[b.format] ?? 0) + b.timesFinished;
    }
    return counts;
  }

  List<WrappedBook> get ratedBooks =>
      finished.where((b) => b.isRated).toList(growable: false);

  /// The rated finishes, best first: a favourite leads among equals, then
  /// the later finish. What stands in for the reader's top books until
  /// they rank them.
  List<WrappedBook> get highestRated => ratedBooks.toList()
    ..sort((a, b) {
      final r = b.rating.compareTo(a.rating);
      if (r != 0) return r;
      if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
      return b.finishedAt!.compareTo(a.finishedAt!);
    });

  /// The rated finishes by whole stars, 5 down to 1, for the by-rating
  /// slide: a 4.5 sits with the fours, anything under one star with the
  /// ones. Half ratings first in each, then the latest finished. Sections
  /// with nothing in them are left out.
  List<({int stars, List<WrappedBook> books})> get ratingSections {
    final byStars = <int, List<WrappedBook>>{};
    for (final b in ratedBooks) {
      byStars.putIfAbsent(b.rating.floor().clamp(1, 5), () => []).add(b);
    }
    int order(WrappedBook a, WrappedBook b) {
      final half = (b.rating % 1).compareTo(a.rating % 1);
      if (half != 0) return half;
      final ta = a.finishedAt, tb = b.finishedAt;
      return ta == null || tb == null ? 0 : tb.compareTo(ta);
    }

    return [
      for (var s = 5; s >= 1; s--)
        if (byStars[s] case final books?) (stars: s, books: books..sort(order)),
    ];
  }

  double get averageRating {
    final rated = ratedBooks;
    if (rated.isEmpty) return 0;
    return rated.fold<double>(0, (s, b) => s + b.rating) / rated.length;
  }

  /// The year's #1, and why it's that book.
  ///
  /// The reader's own ranking decides (their #1 in Top books). Without one,
  /// a book is named only when nothing else could be: the one book finished,
  /// the one favourite, or — with no favourites — the one book rated highest,
  /// at four stars or more. Otherwise none: a tie broken for the reader
  /// isn't their pick, so Wrapped asks them to rank the year instead.
  (WrappedBook, BookOfYearReason)? get bookOfTheYear {
    if (finished.isEmpty) return null;

    final chosen = chosenBookId;
    if (chosen != null) {
      for (final b in finished) {
        if (b.id == chosen) return (b, BookOfYearReason.chosen);
      }
    }
    if (finished.length == 1) {
      return (finished.first, BookOfYearReason.onlyBook);
    }

    final favorites = finished.where((b) => b.isFavorite).toList();
    if (favorites.length == 1) {
      return (favorites.first, BookOfYearReason.favorite);
    }
    if (favorites.isEmpty && ratedBooks.isNotEmpty) {
      final top = ratedBooks.map((b) => b.rating).reduce(math.max);
      final best = ratedBooks.where((b) => b.rating == top).toList();
      if (top >= 4 && best.length == 1) {
        return (best.first, BookOfYearReason.topRated);
      }
    }
    return null;
  }

  /// The books likeliest to make the reader's top list, for the slide that
  /// asks them to rank the year: favourites first, then the highest rated —
  /// four stars and up, or whatever rated highest when nothing reached four.
  List<WrappedBook> get topContenders {
    final best = ratedBooks.isEmpty
        ? 0.0
        : ratedBooks.map((b) => b.rating).reduce(math.max);
    final bar = math.min(4.0, best);
    return finished
        .where((b) => b.isFavorite || (b.isRated && b.rating >= bar))
        .toList()
      ..sort((a, b) {
        if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
        final r = b.rating.compareTo(a.rating);
        return r != 0 ? r : b.finishedAt!.compareTo(a.finishedAt!);
      });
  }

  /// Books read this year with at least an hour in them, most time first,
  /// whatever the format.
  List<WrappedBook> get booksByTime =>
      booksRead.where((b) => b.minutes >= 60).toList()
        ..sort((a, b) => b.minutes.compareTo(a.minutes));

  /// Finished books read on the page — print or ebook — with a known page
  /// count, longest first. Audiobooks are left out: an audiobook's page
  /// count is its print edition's, not what was heard. They're measured by
  /// time instead, in [booksByTime].
  List<WrappedBook> get booksByLength => finished
      .where((b) => b.format != WrappedFormat.audio && b.pages > 0)
      .toList()
    ..sort((a, b) => b.pages.compareTo(a.pages));

  /// The quickest start-to-finish among books with at least two sessions. The
  /// sessions are the evidence the dates are real: marking a book finished
  /// fills in a missing start date with the same day, which would otherwise
  /// make every book logged after the fact a one-day read.
  WrappedBook? get fastestFinish {
    final candidates = finished
        .where((b) => b.sessionCount >= 2 && b.daysToFinish != null)
        .toList();
    if (candidates.length < 2) return null;
    candidates.sort((a, b) => a.daysToFinish!.compareTo(b.daysToFinish!));
    return candidates.first;
  }

  /// The finished book first published longest ago, when one is known.
  WrappedBook? get oldestRead {
    WrappedBook? oldest;
    for (final b in finished) {
      final y = b.firstPublished;
      if (y != null && y < (oldest?.firstPublished ?? 1 << 30)) oldest = b;
    }
    return oldest;
  }

  /// The longest run of days without reading between two reading days, as
  /// the last day before it and the day reading came back. Null under two
  /// reading days.
  ({DateTime from, DateTime to, int days})? get longestBreak {
    final days = readingDays.toList()..sort();
    ({DateTime from, DateTime to, int days})? best;
    for (var i = 1; i < days.length; i++) {
      // Rounded, as a daylight-saving change leaves a 23- or 25-hour day.
      final gap = (days[i].difference(days[i - 1]).inHours / 24).round() - 1;
      if (gap > (best?.days ?? 0)) {
        best = (from: days[i - 1], to: days[i], days: gap);
      }
    }
    return best;
  }

  /// Every author finished this year with their books: most books first,
  /// then most time read, then by name.
  List<(String, List<WrappedBook>)> get authorRanking =>
      _rankBy(finished, (b) => b.author);

  /// The author with the most books finished this year, given at least two.
  (String, List<WrappedBook>)? get topAuthor => _first(authorRanking);

  /// The same for audiobook narrators.
  (String, List<WrappedBook>)? get topNarrator => _first(
    _rankBy(
      finished.where((b) => b.format == WrappedFormat.audio),
      (b) => b.narrator ?? '',
    ),
  );

  static (String, List<WrappedBook>)? _first(
    List<(String, List<WrappedBook>)> ranking,
  ) => ranking.isNotEmpty && ranking.first.$2.length >= 2
      ? ranking.first
      : null;

  static List<(String, List<WrappedBook>)> _rankBy(
    Iterable<WrappedBook> books,
    String Function(WrappedBook) key,
  ) {
    final groups = <String, List<WrappedBook>>{};
    for (final b in books) {
      final k = key(b).trim();
      if (k.isEmpty) continue;
      groups.putIfAbsent(k, () => []).add(b);
    }
    int time(List<WrappedBook> l) => l.fold(0, (s, x) => s + x.minutes);
    final entries = groups.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.length.compareTo(a.value.length);
        if (byCount != 0) return byCount;
        final byTime = time(b.value).compareTo(time(a.value));
        return byTime != 0 ? byTime : a.key.compareTo(b.key);
      });
    return [for (final e in entries) (e.key, e.value)];
  }

  ReaderPersonality? get personality => ReaderPersonality.of(this);

  String monthName(int month) =>
      DateFormat('MMMM').format(DateTime(year, month));

  // ── formatting ─────────────────────────────────────────────────────────────

  /// "142h", "12h 30m", "45m" — hours carry the weight once there are many.
  static String formatMinutes(int minutes) {
    final hours = minutes ~/ 60;
    final mins = minutes % 60;
    if (hours == 0) return '${mins}m';
    if (hours >= 100 || mins == 0) return '${hours}h';
    return '${hours}h ${mins}m';
  }

  static String formatNumber(int n) => NumberFormat('#,###').format(n);

  static String plural(int n, String one, [String? many]) =>
      '${formatNumber(n)} ${n == 1 ? one : (many ?? '${one}s')}';

  String formatMeasure(WrappedMeasure measure, int value) => switch (measure) {
        WrappedMeasure.minutes => formatMinutes(value),
        WrappedMeasure.pages => plural(value, 'page'),
        WrappedMeasure.sessions => plural(value, 'session'),
        WrappedMeasure.books => plural(value, 'book'),
      };

  // ── computation ────────────────────────────────────────────────────────────

  factory YearWrapped.forYear({
    required List<Map<String, dynamic>> books,
    required List<Map<String, dynamic>> sessions,
    required int year,
    DateTime? now,
    int? chosenBookId,
    List<int> rankedIds = const [],
  }) {
    final today = now ?? DateTime.now();

    final bookRows = <int, Map<String, dynamic>>{};
    for (final b in books) {
      bookRows[_asInt(b['id'])] = b;
    }

    WrappedFormat formatOfRow(Map<String, dynamic>? row) =>
        switch (_asInt(row?['book_type_id'])) {
          BookType.audiobook => WrappedFormat.audio,
          BookType.ebook => WrappedFormat.ebook,
          _ => WrappedFormat.physical,
        };

    final minutesByMonth = List.filled(12, 0);
    final pagesByMonth = List.filled(12, 0);
    final sessionsByMonth = List.filled(12, 0);
    final booksByMonth = List.filled(12, 0);

    final minutesByBook = <int, int>{};
    final pagesByBook = <int, int>{};
    final sessionsByBook = <int, int>{};

    final minutesByDay = <int, int>{}; // epoch day → minutes
    final pagesByDay = <int, int>{};
    final sessionsByDay = <int, int>{};
    final weeks = <int>{};

    final weekdayMinutes = <int, int>{};
    final weekdaySessions = <int, int>{};
    final daypartMinutes = <int, int>{};
    final daypartSessions = <int, int>{};

    var totalMinutes = 0;
    var totalPages = 0;
    var totalSessions = 0;
    var clocked = 0;
    var timed = 0;
    var speedPages = 0;
    var speedMinutes = 0;
    DateTime? firstSession;
    WrappedMoment? longest;
    int? longestBookId;
    WrappedMoment? night;
    int? nightBookId;
    WrappedMoment? morning;
    int? morningBookId;

    for (final s in sessions) {
      final at = _asDate(s['date']);
      if (at == null || at.year != year) continue;

      final minutes = _asInt(s['duration_minutes']).clamp(0, 1 << 30);
      final pages = _asInt(s['pages_read']).clamp(0, 1 << 30);
      final bookId = _asInt(s['book_id']);
      final month = at.month - 1;
      final day = _epochDay(at);

      totalSessions++;
      totalMinutes += minutes;
      totalPages += pages;
      if (minutes > 0) timed++;

      minutesByMonth[month] += minutes;
      pagesByMonth[month] += pages;
      sessionsByMonth[month] += 1;

      minutesByBook[bookId] = (minutesByBook[bookId] ?? 0) + minutes;
      pagesByBook[bookId] = (pagesByBook[bookId] ?? 0) + pages;
      sessionsByBook[bookId] = (sessionsByBook[bookId] ?? 0) + 1;

      minutesByDay[day] = (minutesByDay[day] ?? 0) + minutes;
      pagesByDay[day] = (pagesByDay[day] ?? 0) + pages;
      sessionsByDay[day] = (sessionsByDay[day] ?? 0) + 1;
      weeks.add(ReadingStats.weekOrdinal(at));

      // The small hours belong to the night before, as on the Statistics
      // page's weekday chart.
      final weekday = readingWeekday(at);
      weekdayMinutes[weekday] = (weekdayMinutes[weekday] ?? 0) + minutes;
      weekdaySessions[weekday] = (weekdaySessions[weekday] ?? 0) + 1;
      if (hasRealClockTime(at)) {
        clocked++;
        final part = daypartOf(at.hour);
        daypartMinutes[part] = (daypartMinutes[part] ?? 0) + minutes;
        daypartSessions[part] = (daypartSessions[part] ?? 0) + 1;

        final clock = at.hour * 60 + at.minute;
        if (at.hour >= 22 || at.hour < kReadingDayStartHour) {
          final late = at.hour < kReadingDayStartHour ? clock + 1440 : clock;
          if (late > (night?.value ?? -1)) {
            night = WrappedMoment(date: at, value: late);
            nightBookId = bookId;
          }
        } else if (at.hour < 8 && clock < (morning?.value ?? 1 << 30)) {
          morning = WrappedMoment(date: at, value: clock);
          morningBookId = bookId;
        }
      }

      if (formatOfRow(bookRows[bookId]) != WrappedFormat.audio &&
          minutes > 0 &&
          pages > 0) {
        speedPages += pages;
        speedMinutes += minutes;
      }

      if (minutes > (longest?.value ?? 0)) {
        longest = WrappedMoment(date: at, value: minutes);
        longestBookId = bookId;
      }
      if (firstSession == null || at.isBefore(firstSession)) {
        firstSession = at;
      }
    }

    // [read] is the year's last finished read of the book, which gives its
    // dates and rating; null for a book read in the year but not finished.
    WrappedBook buildBook(
      int id,
      Map<String, dynamic> row,
      Completion? read, {
      int times = 0,
    }) =>
        WrappedBook(
          id: id,
          title: row['title']?.toString() ?? '',
          author: row['author']?.toString() ?? '',
          narrator: row['narrator']?.toString(),
          rating: read == null ? _asDouble(row['rating']) : read.rating ?? 0,
          isFavorite: _asInt(row['is_favorite']) == 1,
          coverPath: row['cover_path'] as String?,
          coverShape: _asIntOrNull(row['cover_shape']),
          pages: _asInt(row['page_count']).clamp(0, 1 << 30),
          durationMinutes: formatOfRow(row) == WrappedFormat.audio
              ? _asInt(row['duration_minutes']).clamp(0, 1 << 30)
              : 0,
          format: formatOfRow(row),
          finishedAt: read?.finishedAt,
          startedAt:
              read == null ? _asDate(row['date_started']) : read.startedAt,
          minutes: minutesByBook[id] ?? 0,
          pagesRead: pagesByBook[id] ?? 0,
          sessionCount: sessionsByBook[id] ?? 0,
          firstPublished: switch (_asIntOrNull(row['first_published'])) {
            final y? when y > 0 => y,
            _ => null,
          },
          timesFinished: times,
        );

    final finished = <WrappedBook>[];
    final finishedIds = <int>{};
    for (final row in books) {
      // Every read finished in the year counts, each in its month; the book
      // is listed once, as its last read of the year.
      final reads = [
        for (final c in ReadState.completions(row))
          if (c.finishedAt?.year == year) c,
      ];
      if (reads.isEmpty) continue;
      final id = _asInt(row['id']);
      finished.add(buildBook(id, row, reads.last, times: reads.length));
      finishedIds.add(id);
      for (final c in reads) {
        booksByMonth[c.finishedAt!.month - 1] += 1;
      }
    }
    finished.sort((a, b) => a.finishedAt!.compareTo(b.finishedAt!));

    // Authors are matched loosely — case and surrounding spaces aside — so
    // "Mark Twain" and "mark twain " are one person.
    String authorKey(String a) => a.trim().toLowerCase();
    final earlierAuthors = <String>{};
    var hasEarlierFinish = false;
    for (final row in books) {
      if (!ReadState.completedDates(row).any((d) => d.year < year)) continue;
      hasEarlierFinish = true;
      final key = authorKey(row['author']?.toString() ?? '');
      if (key.isNotEmpty) earlierAuthors.add(key);
    }
    final newAuthors = hasEarlierFinish
        ? finished
            .map((b) => authorKey(b.author))
            .where((k) => k.isNotEmpty && !earlierAuthors.contains(k))
            .toSet()
            .length
        : null;

    final booksRead = <WrappedBook>[
      ...finished.where((b) => b.sessionCount > 0),
      for (final id in sessionsByBook.keys)
        if (!finishedIds.contains(id) && bookRows[id] != null)
          buildBook(id, bookRows[id]!, null),
    ];

    WrappedMoment? withBook(WrappedMoment? m, int? id) {
      if (m == null) return null;
      WrappedBook? book;
      for (final b in booksRead) {
        if (b.id == id) book = b;
      }
      return WrappedMoment(date: m.date, value: m.value, book: book);
    }

    longest = withBook(longest, longestBookId);
    night = withBook(night, nightBookId);
    morning = withBook(morning, morningBookId);

    // Longest run of consecutive days, within the year.
    final days = sessionsByDay.keys.toList()..sort();
    var streak = days.isEmpty ? 0 : 1;
    var streakStart = days.isEmpty ? null : days.first;
    var run = 1;
    var runStart = days.isEmpty ? 0 : days.first;
    for (var i = 1; i < days.length; i++) {
      if (days[i] - days[i - 1] == 1) {
        run++;
      } else {
        run = 1;
        runStart = days[i];
      }
      if (run > streak) {
        streak = run;
        streakStart = runStart;
      }
    }

    // Best day, in whichever unit the year is told in.
    final dayValues = totalMinutes > 0
        ? minutesByDay
        : totalPages > 0
            ? pagesByDay
            : sessionsByDay;
    WrappedMoment? bestDay;
    for (final day in days) {
      final value = dayValues[day] ?? 0;
      if (value > (bestDay?.value ?? 0)) {
        bestDay = WrappedMoment(date: _fromEpochDay(day), value: value);
      }
    }

    var weeksSpanned = 0;
    if (firstSession != null) {
      final isCurrent = year == today.year;
      final end = isCurrent ? today : DateTime(year, 12, 31);
      weeksSpanned = ReadingStats.weekOrdinal(end) -
          ReadingStats.weekOrdinal(firstSession) +
          1;
    }

    return YearWrapped(
      year: year,
      isInProgress: year == today.year,
      minutes: totalMinutes,
      sessions: totalSessions,
      pages: totalPages,
      finished: List.unmodifiable(finished),
      booksRead: List.unmodifiable(booksRead),
      minutesByMonth: List.unmodifiable(minutesByMonth),
      pagesByMonth: List.unmodifiable(pagesByMonth),
      sessionsByMonth: List.unmodifiable(sessionsByMonth),
      booksByMonth: List.unmodifiable(booksByMonth),
      activeDays: days.length,
      readingDays: Set.unmodifiable(days.map(_fromEpochDay)),
      dayAmounts: Map.unmodifiable({
        for (final day in days) _fromEpochDay(day): dayValues[day] ?? 0,
      }),
      longestStreak: streak,
      longestStreakStart:
          streakStart == null ? null : _fromEpochDay(streakStart),
      activeWeeks: weeks.length,
      weeksSpanned: weeksSpanned,
      longestSession: longest,
      latestNight: night,
      earliestMorning: morning,
      bestDay: bestDay,
      weekdayMinutes: weekdayMinutes,
      weekdaySessions: weekdaySessions,
      daypartMinutes: daypartMinutes,
      daypartSessions: daypartSessions,
      clockedSessions: clocked,
      timedSessions: timed,
      speedPages: speedPages,
      speedMinutes: speedMinutes,
      newAuthors: newAuthors,
      chosenBookId: chosenBookId,
      topRanked: List.unmodifiable([
        for (final id in rankedIds)
          for (final b in finished)
            if (b.id == id) b,
      ]),
    );
  }

  // ── parsing ────────────────────────────────────────────────────────────────
  //
  // Rows arrive as ints or strings depending on the column and the writer, the
  // same way MonthlyRecap and ReadingStats treat these maps.

  static int _asInt(dynamic v) =>
      v is int ? v : int.tryParse(v?.toString() ?? '') ?? 0;

  static int? _asIntOrNull(dynamic v) =>
      v is int ? v : int.tryParse(v?.toString() ?? '');

  static double _asDouble(dynamic v) => v is num
      ? v.toDouble()
      : double.tryParse(v?.toString() ?? '') ?? 0.0;

  static DateTime? _asDate(dynamic v) {
    final s = v?.toString();
    if (s == null || s.isEmpty) return null;
    return DateTime.tryParse(s);
  }
}

/// Whole days since the epoch, in UTC so a DST change can't move a date.
int _epochDay(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

DateTime _fromEpochDay(int day) {
  final utc = DateTime.fromMillisecondsSinceEpoch(day * 86400000, isUtc: true);
  return DateTime(utc.year, utc.month, utc.day);
}
