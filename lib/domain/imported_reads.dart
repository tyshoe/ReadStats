import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/domain/read_plan.dart';

/// Reading history an importer brings in beyond what a book's row gives
/// (`ReadsFromBookRow`): Goodreads' Read Count, Bookmory's list of reads.
abstract final class ImportedReads {
  /// The most reads a Read Count adds, so a bad cell can't make hundreds.
  static const maxEarlierReads = 20;

  /// [reads], the ones a Goodreads row gave, with the reads its [readCount]
  /// says are missing added before them — finished, without dates, since
  /// Goodreads keeps only the last read's. Like any undated finished read
  /// they count toward lifetime totals, never a year.
  ///
  /// Only for books on Finished or Reading: on another shelf the count can't
  /// be told apart from the attempt the shelf stands for. The rating and
  /// review stay on the read the book shows them from
  /// ([ReadHistory.rated]), which an earlier finished read can become on a
  /// book being read again.
  static List<Read> withEarlierReads(
    List<Read> reads, {
    required int readCount,
    required int? shelfId,
  }) {
    if (shelfId != Shelf.finished && shelfId != Shelf.currentlyReading) {
      return reads;
    }
    if (reads.isEmpty) return reads;
    final missing =
        (readCount - reads.length).clamp(0, maxEarlierReads).toInt();
    if (missing == 0) return reads;

    // An undated read is ordered by when it was made; make each one just
    // before the first read so the dated ones stay the latest.
    DateTime? first;
    for (final r in reads) {
      final at = ReadHistory.parse(r.startedAt) ??
          ReadHistory.parse(r.finishedAt) ??
          ReadHistory.parse(r.createdAt);
      if (at != null && (first == null || at.isBefore(first))) first = at;
    }
    final base = first ?? DateTime(2000);

    final rated = ReadHistory.rated(reads);
    final all = [
      for (final r in reads)
        identical(r, rated) ? r.copyWith(rating: null, review: null) : r,
      for (var i = 0; i < missing; i++)
        Read(
          bookId: reads.first.bookId,
          status: ReadStatus.finished,
          createdAt:
              base.subtract(Duration(seconds: missing - i)).toIso8601String(),
        ),
    ];
    if (rated != null) {
      final target = ReadHistory.rated(all)!;
      final i = all.indexWhere((r) => identical(r, target));
      all[i] = target.copyWith(rating: rated.rating, review: rated.review);
    }
    return all;
  }

  /// The change that gives the book in [state] exactly [reads], replacing
  /// those it has. Stored reads kept in [reads] keep their ids; sessions go
  /// to the read they fall in.
  ///
  /// The shelf follows the latest read where it has to: Reading while one
  /// is going on, and Finished or Unfinished by how the last one ended when
  /// the book is on one of those three. To Read and custom shelves stay.
  /// Reads that can't be a book's history (none, or two going on) leave the
  /// book as it is.
  static ReadPlan plan(BookReadState state, List<Read> reads) {
    if (reads.isEmpty || reads.where((r) => r.isReading).length > 1) {
      return ReadPlan(reads: state.reads);
    }
    final latest = ReadHistory.latest(reads)!;
    final shelf = state.shelfId;
    final ended = latest.isFinished ? Shelf.finished : Shelf.unfinished;
    final int? moveTo;
    if (latest.isReading) {
      moveTo = shelf == Shelf.currentlyReading ? null : Shelf.currentlyReading;
    } else if (shelf == Shelf.currentlyReading ||
        shelf == Shelf.finished ||
        shelf == Shelf.unfinished) {
      moveTo = shelf == ended ? null : ended;
    } else {
      moveTo = null;
    }
    return ReadPlan(
      reads: reads,
      sessionReads: ReadPlan.assignSessions(reads, state.sessions),
      shelfId: moveTo,
    );
  }
}
