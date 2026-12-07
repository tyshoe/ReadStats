import 'package:read_stats/data/models/book_type.dart';

/// How long is left in a book being read, with every figure that goes into
/// it, so the book page can show the estimate and explain it from one place
/// and the two never disagree.
///
/// * Print and ebooks: pages left (the book's page count less every page
///   logged) at the reader's pace in this book. The pace counts only sessions
///   logged with both pages and a time: a session with pages and no time
///   would make the pace look faster than it is, and one with a time and no
///   pages slower. The pace is rounded to whole pages an hour before it's
///   used, so the sum shown to the reader works out exactly.
/// * Audiobooks: the book's length less the time listened.
class TimeLeftEstimate {
  final bool isAudio;

  /// The book's length: pages, or minutes for an audiobook.
  final int total;

  /// Pages read, or minutes listened, across every session.
  final int done;

  /// Print only: the pages and minutes of the sessions that set the pace,
  /// and how many sessions that is.
  final int pacePages;
  final int paceMinutes;
  final int paceSessions;

  /// Print only: sessions left out of the pace for lacking pages or a time.
  final int skippedSessions;

  /// Print only: the pace, rounded. Zero for an audiobook.
  final int pagesPerHour;

  final int minutesLeft;

  /// The length of an average session of this book with a time, in minutes.
  final int averageSession;

  const TimeLeftEstimate._({
    required this.isAudio,
    required this.total,
    required this.done,
    required this.pacePages,
    required this.paceMinutes,
    required this.paceSessions,
    required this.skippedSessions,
    required this.pagesPerHour,
    required this.minutesLeft,
    required this.averageSession,
  });

  /// Pages, or minutes, still to go.
  int get remaining => total - done;

  /// Sessions of [averageSession] it would take, rounded up.
  int get sessionsLeft =>
      averageSession > 0 ? (minutesLeft / averageSession).ceil() : 0;

  /// The estimate for [book] (a books row) from its [sessions] (sessions
  /// rows). Null when there's nothing to estimate: no length, already read
  /// to the end, or — for print — no session with both pages and a time.
  static TimeLeftEstimate? of(
    Map<String, dynamic> book,
    List<Map<String, dynamic>> sessions,
  ) {
    final isAudio = book['book_type_id'] == BookType.audiobook;
    final total = isAudio
        ? (book['duration_minutes'] as int?) ?? 0
        : (book['page_count'] as int?) ?? 0;
    if (total <= 0) return null;

    var pages = 0, minutes = 0, timed = 0;
    var pacePages = 0, paceMinutes = 0, paceSessions = 0, skipped = 0;
    for (final s in sessions) {
      final p = (s['pages_read'] as num?)?.toInt() ?? 0;
      final m = (s['duration_minutes'] as num?)?.toInt() ?? 0;
      pages += p;
      minutes += m;
      if (m > 0) timed++;
      if (p > 0 && m > 0) {
        pacePages += p;
        paceMinutes += m;
        paceSessions++;
      } else if (p > 0 || m > 0) {
        skipped++;
      }
    }
    final averageSession = timed > 0 ? (minutes / timed).round() : 0;

    final done = isAudio ? minutes : pages;
    if (done >= total) return null;

    if (isAudio) {
      return TimeLeftEstimate._(
        isAudio: true,
        total: total,
        done: done,
        pacePages: 0,
        paceMinutes: 0,
        paceSessions: 0,
        skippedSessions: 0,
        pagesPerHour: 0,
        minutesLeft: total - done,
        averageSession: averageSession,
      );
    }

    if (paceMinutes <= 0) return null;
    final perHour = (pacePages * 60 / paceMinutes).round().clamp(1, 1 << 31);
    return TimeLeftEstimate._(
      isAudio: false,
      total: total,
      done: done,
      pacePages: pacePages,
      paceMinutes: paceMinutes,
      paceSessions: paceSessions,
      skippedSessions: skipped,
      pagesPerHour: perHour,
      minutesLeft: ((total - done) * 60 / perHour).round(),
      averageSession: averageSession,
    );
  }
}
