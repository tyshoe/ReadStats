import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/read_state.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/utils/reading_clock.dart';

/// Lifetime, identity-level reading metrics derived from the user's books and
/// sessions. This is deliberately the *cumulative* view (who you are as a
/// reader) — distinct from the Statistics page, which handles time-bounded
/// analytical breakdowns.
class ReadingStats {
  final int booksFinished;
  final int totalPagesRead;
  final int totalMinutes;
  final int totalSessions;
  final int currentWeekStreak;
  final int longestWeekStreak;
  final int booksThisYear;
  final int pagesThisYear;
  final int minutesThisYear;
  final int reviewsWritten;
  final int ratedCount;
  final double averageRating;
  final int audiobooksFinished;
  final int ebooksFinished;
  final int physicalFinished;
  final int maxBookPages;
  final int maxSessionPages;
  final int maxSessionMinutes;
  final int maxSessionPph; // best pages-per-hour in a single qualifying session
  final DateTime? readingSince;

  /// Different authors with a book finished, matched as Recap matches them:
  /// the author field trimmed and lower-cased.
  final int authorsRead;

  /// Of [authorsRead], those not finished before the span these stats cover
  /// — every one of them, for lifetime stats; for a season's, the authors
  /// first finished in it (see [ReadingStats.from]'s `knownAuthors`).
  final int newAuthors;

  /// Finished reads after a book's first: a book read three times is two.
  final int rereadsFinished;

  /// Sessions with any reading between midnight and 4am — begun in those
  /// hours, or run on past midnight. Only sessions with a real clock time.
  final int lateNights;

  /// Sessions begun between 4am and 6am, with a real clock time.
  final int earlyStarts;

  /// Reads given up on: abandoned reads, or a book on the Unfinished shelf
  /// from before reads were kept.
  final int booksSetDown;

  const ReadingStats({
    this.authorsRead = 0,
    this.newAuthors = 0,
    this.rereadsFinished = 0,
    this.lateNights = 0,
    this.earlyStarts = 0,
    this.booksSetDown = 0,
    required this.booksFinished,
    required this.totalPagesRead,
    required this.totalMinutes,
    required this.totalSessions,
    required this.currentWeekStreak,
    required this.longestWeekStreak,
    required this.booksThisYear,
    required this.pagesThisYear,
    required this.minutesThisYear,
    required this.reviewsWritten,
    required this.ratedCount,
    required this.averageRating,
    required this.audiobooksFinished,
    required this.ebooksFinished,
    required this.physicalFinished,
    required this.maxBookPages,
    required this.maxSessionPages,
    required this.maxSessionMinutes,
    required this.maxSessionPph,
    required this.readingSince,
  });

  int get totalHours => totalMinutes ~/ 60;
  int get hoursThisYear => minutesThisYear ~/ 60;

  bool get isEmpty =>
      booksFinished == 0 && totalSessions == 0 && totalPagesRead == 0;

  /// The key two author fields match on — the rule Recap's "Authors new to
  /// you" uses, so the two can't disagree about who is new.
  static String authorKey(Object? author) =>
      author?.toString().trim().toLowerCase() ?? '';

  /// Whether a session at [at] lasting [minutes] counts toward [lateNights].
  static bool isLateNight(DateTime at, int minutes) {
    if (!hasRealClockTime(at)) return false;
    if (at.hour < 4) return true;
    final end = at.add(Duration(minutes: minutes));
    return end.day != at.day || end.month != at.month || end.year != at.year;
  }

  /// Whether a session at [at] counts toward [earlyStarts].
  static bool isEarlyStart(DateTime at) =>
      hasRealClockTime(at) && at.hour >= 4 && at.hour < 6;

  /// How many reads of [book], a books row, were given up on.
  static int setDownCount(Map<String, dynamic> book) {
    final reads = ReadState.readsOf(book);
    if (reads == null) {
      return _asInt(book['shelf_id']) == Shelf.unfinished ? 1 : 0;
    }
    return reads.where((r) => r.status == ReadStatus.abandoned).length;
  }

  /// Compute the stats from the in-memory book and session maps that the app
  /// already passes between pages. Parsing is defensive because values may
  /// arrive as ints or strings depending on the source.
  ///
  /// [knownAuthors] are authors already finished before these books — for a
  /// season, those finished before it began — so [newAuthors] counts only
  /// the rest. Left out, every author is new.
  factory ReadingStats.from({
    required List<Map<String, dynamic>> books,
    required List<Map<String, dynamic>> sessions,
    Set<String> knownAuthors = const {},
  }) {
    final now = DateTime.now();

    var booksFinished = 0;
    var booksThisYear = 0;
    var reviewsWritten = 0;
    var ratedCount = 0;
    var ratingSum = 0.0;
    var audiobooksFinished = 0;
    var ebooksFinished = 0;
    var physicalFinished = 0;
    var maxBookPages = 0;
    var rereadsFinished = 0;
    var booksSetDown = 0;
    final authors = <String>{};
    DateTime? readingSince;
    // Audiobook sessions have no meaningful page count, so they're excluded
    // from the reading-speed badge below.
    final audiobookIds = <int>{};

    for (final book in books) {
      final typeId = _asInt(book['book_type_id']);
      final isAudiobook = typeId == BookType.audiobook;
      if (isAudiobook) audiobookIds.add(_asInt(book['id']));

      // Every completed read counts: a book read twice is two books
      // finished, each in the year it ended in.
      final completions = ReadState.completions(book);
      for (final c in completions) {
        booksFinished++;
        if (isAudiobook) {
          audiobooksFinished++;
        } else if (typeId == BookType.ebook) {
          ebooksFinished++;
        } else if (BookType.physical.contains(typeId)) {
          physicalFinished++;
        }
        if (c.finishedAt?.year == now.year) booksThisYear++;
      }
      if (completions.isNotEmpty) {
        final pages = _asInt(book['page_count']);
        if (pages > maxBookPages) maxBookPages = pages;
        rereadsFinished += completions.length - 1;
        final author = authorKey(book['author']);
        if (author.isNotEmpty) authors.add(author);
      }
      booksSetDown += setDownCount(book);

      // "Reading since" anchors to the earliest sign of activity on any book,
      // not just finished ones. date_added is set on every insert, so this
      // stays stable instead of jumping when a book gains/loses a finish date.
      for (final key in const ['date_added', 'date_started', 'date_finished']) {
        final d = _asDate(book[key]);
        if (d != null) readingSince = _earliest(readingSince, d);
      }

      final rating = _asDouble(book['rating']);
      if (rating != null && rating > 0) {
        ratedCount++;
        ratingSum += rating;
      }

      final review = book['user_review']?.toString().trim() ?? '';
      if (review.isNotEmpty) reviewsWritten++;
    }

    var totalPages = 0;
    var totalMinutes = 0;
    var pagesThisYear = 0;
    var minutesThisYear = 0;
    var maxSessionPages = 0;
    var maxSessionMinutes = 0;
    var maxSessionPph = 0;
    var lateNights = 0;
    var earlyStarts = 0;
    final weeks = <int>{};

    for (final session in sessions) {
      final pages = _asInt(session['pages_read']);
      final minutes = _asInt(session['duration_minutes']);
      totalPages += pages;
      totalMinutes += minutes;
      if (pages > maxSessionPages) maxSessionPages = pages;
      if (minutes > maxSessionMinutes) maxSessionMinutes = minutes;

      // Reading speed (pages/hour): only count substantial, page-based sessions
      // so a tiny sliver (e.g. 1 page in 1 min) can't inflate the badge. Pages
      // are first-party data the reader can verify, unlike estimated word counts.
      final bookId = _asInt(session['book_id']);
      final isAudiobook = audiobookIds.contains(bookId);
      if (!isAudiobook && minutes >= 10 && pages >= 10) {
        final pph = (pages * 60 / minutes).round();
        if (pph > maxSessionPph) maxSessionPph = pph;
      }

      final date = _asDate(session['date']);
      if (date != null) {
        if (isLateNight(date, minutes)) lateNights++;
        if (isEarlyStart(date)) earlyStarts++;
        weeks.add(weekOrdinal(date));
        if (date.year == now.year) {
          pagesThisYear += pages;
          minutesThisYear += minutes;
        }
        readingSince = _earliest(readingSince, date);
      }
    }

    return ReadingStats(
      booksFinished: booksFinished,
      totalPagesRead: totalPages,
      totalMinutes: totalMinutes,
      totalSessions: sessions.length,
      currentWeekStreak: _currentWeekStreak(weeks, now),
      longestWeekStreak: _longestWeekStreak(weeks),
      booksThisYear: booksThisYear,
      pagesThisYear: pagesThisYear,
      minutesThisYear: minutesThisYear,
      reviewsWritten: reviewsWritten,
      ratedCount: ratedCount,
      averageRating: ratedCount > 0 ? ratingSum / ratedCount : 0,
      audiobooksFinished: audiobooksFinished,
      ebooksFinished: ebooksFinished,
      physicalFinished: physicalFinished,
      maxBookPages: maxBookPages,
      maxSessionPages: maxSessionPages,
      maxSessionMinutes: maxSessionMinutes,
      maxSessionPph: maxSessionPph,
      readingSince: readingSince,
      authorsRead: authors.length,
      newAuthors: authors.difference(knownAuthors).length,
      rereadsFinished: rereadsFinished,
      lateNights: lateNights,
      earlyStarts: earlyStarts,
      booksSetDown: booksSetDown,
    );
  }

  // ── streak math (weeks) ────────────────────────────────────────────────────
  // Weeks suit book reading better than days: a session keeps the week alive,
  // so the streak rewards sustained habit without punishing a skipped day.

  /// Consecutive weeks read up to now. This week or last week keeps it alive.
  static int _currentWeekStreak(Set<int> weeks, DateTime now) {
    if (weeks.isEmpty) return 0;
    var w = weekOrdinal(now);
    if (!weeks.contains(w)) w -= 1;
    var streak = 0;
    while (weeks.contains(w)) {
      streak++;
      w -= 1;
    }
    return streak;
  }

  /// Longest run of consecutive weeks ever achieved.
  static int _longestWeekStreak(Set<int> weeks) {
    if (weeks.isEmpty) return 0;
    final sorted = weeks.toList()..sort();
    var longest = 1;
    var run = 1;
    for (var i = 1; i < sorted.length; i++) {
      if (sorted[i] - sorted[i - 1] == 1) {
        run++;
      } else {
        run = 1;
      }
      if (run > longest) longest = run;
    }
    return longest;
  }

  // ── parsing helpers ────────────────────────────────────────────────────────

  static int _asInt(dynamic v) =>
      v is int ? v : int.tryParse(v?.toString() ?? '') ?? 0;

  static double? _asDouble(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '');

  static DateTime? _asDate(dynamic v) {
    final s = v?.toString();
    if (s == null || s.isEmpty) return null;
    return DateTime.tryParse(s);
  }

  static DateTime _earliest(DateTime? current, DateTime candidate) =>
      (current == null || candidate.isBefore(current)) ? candidate : current;

  /// Whole days since the Unix epoch, computed in UTC so daylight-saving
  /// transitions never shift a date across a boundary.
  static int _epochDay(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

  /// Sunday-aligned week number (1970-01-04 was a Sunday) — the same weeks
  /// as the calendar's rows and weekly goals, so a streak drawn on the
  /// calendar lines up with its weeks.
  ///
  /// Public because the streak reminder has to agree with the streak shown on
  /// Profile — two definitions of "week" would let a notification warn about a
  /// streak the app says is fine.
  static int weekOrdinal(DateTime d) => (_epochDay(d) - 3) ~/ 7;
}
