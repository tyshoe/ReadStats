import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/domain/read_plan.dart';

/// The one translation from a book row in the old shape — one pair of dates,
/// one rating — to reads. The v19 migration, restoring a backup without
/// reads, the importers, the demo and every new book use it, so they agree.
///
/// | Row                                   | Reads                            |
/// |---------------------------------------|----------------------------------|
/// | To Read or custom, no dates           | none                             |
/// | To Read or custom, start only         | one abandoned, no end            |
/// | To Read or custom, finish date        | one finished; shelf → Finished   |
/// | Reading, no finish                    | one reading                      |
/// | Reading with a finish date            | finished + reading (a reread)    |
/// | Finished                              | one finished                     |
/// | Unfinished                            | one abandoned, ending on the     |
/// |                                       | finish date                      |
///
/// Never invents or drops a date. In a reread, the earlier read keeps the
/// book's dates and the new one starts on the day of its first session after
/// the finish (or has no start) — unless the book's start comes after its
/// finish, in which case the start is the reread's. Sessions after the finish
/// day go to the reread; the rest to the earlier read. The rating and review
/// go on the read [ReadHistory.rated] picks: the earlier read in a reread.
abstract final class ReadsFromBookRow {
  /// The book's reads and their sessions. [ReadPlan.shelfId] is the shelf the
  /// row should be on — set only for a To Read book with a finish date, which
  /// moves to Finished when migrating; callers making live changes ignore it.
  static ReadPlan derive(
    Map<String, dynamic> book,
    List<SessionLink> sessions, {
    required DateTime now,
  }) {
    final bookId = book['id'] as int;
    final shelf = book['shelf_id'] is int
        ? book['shelf_id'] as int
        : int.tryParse('${book['shelf_id'] ?? ''}');
    final start = _text(book['date_started']);
    final finish = _text(book['date_finished']);
    final created = now.toIso8601String();

    Read read(int status, String? started, String? finished) => Read(
          bookId: bookId,
          status: status,
          startedAt: started,
          finishedAt: finished,
          createdAt: created,
        );

    var reads = <Read>[];
    int? moveTo;
    switch (shelf) {
      case Shelf.currentlyReading:
        if (finish == null) {
          reads = [read(ReadStatus.reading, start, null)];
        } else {
          final finishDay = ReadHistory.dayOf(finish);
          final startDay = ReadHistory.dayOf(start);
          final startIsReread = startDay != null &&
              finishDay != null &&
              startDay.isAfter(finishDay);
          String? rereadStart;
          if (startIsReread) {
            rereadStart = start;
          } else if (finishDay != null) {
            DateTime? first;
            for (final s in sessions) {
              final d = ReadHistory.dayOf(s.date);
              if (d != null &&
                  d.isAfter(finishDay) &&
                  (first == null || d.isBefore(first))) {
                first = d;
              }
            }
            rereadStart = first?.toIso8601String();
          }
          reads = [
            read(ReadStatus.finished, startIsReread ? null : start, finish),
            read(ReadStatus.reading, rereadStart, null),
          ];
        }
      case Shelf.finished:
        reads = [read(ReadStatus.finished, start, finish)];
      case Shelf.unfinished:
        reads = [read(ReadStatus.abandoned, start, finish)];
      default:
        if (finish != null) {
          reads = [read(ReadStatus.finished, start, finish)];
          moveTo = Shelf.finished;
        } else if (start != null) {
          reads = [read(ReadStatus.abandoned, start, null)];
        }
    }

    if (reads.isEmpty) return const ReadPlan(reads: []);

    final rating = book['rating'] is num
        ? (book['rating'] as num).toDouble()
        : double.tryParse('${book['rating'] ?? ''}');
    final review = _text(book['user_review']);
    final rated = ReadHistory.rated(reads)!;
    final i = reads.indexWhere((r) => identical(r, rated));
    reads[i] = rated.copyWith(rating: rating, review: review);

    return ReadPlan(
      reads: reads,
      sessionReads: ReadPlan.assignSessions(reads, [
        // Every session takes its read from the new set.
        for (final s in sessions) (id: s.id, date: s.date, readId: null),
      ]),
      shelfId: moveTo,
    );
  }

  static String? _text(Object? v) {
    final s = v?.toString();
    return s == null || s.isEmpty ? null : s;
  }
}
