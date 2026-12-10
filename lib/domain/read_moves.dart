import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/domain/read_plan.dart';
import 'package:read_stats/domain/reads_from_book_row.dart';

/// What the app's shelf and date controls do to a book's reads. The pages
/// still edit one pair of dates and pick a shelf (the `ReadingDates` rule);
/// these turn that into reads, so the book's mirror shows what the page did.
abstract final class ReadMoves {
  static const Object _keep = Object();

  /// Moves the book to [shelfId] (null or the same shelf: no move) and
  /// applies [dates], the `date_started` / `date_finished` values the page
  /// changed (ISO strings, null to clear).
  ///
  /// * → Reading: with no reading read, start one. Its start is the changed
  ///   start if there is one, else its first session ([firstSessionSince]),
  ///   else [day].
  /// * → Finished: the reading read becomes finished, on the changed finish
  ///   date (or none). With no reading read: an abandoned latest read becomes
  ///   finished; a finished latest read gets a new finished read if the page
  ///   set a new finish date (read again), else nothing; with no reads, one
  ///   finished read.
  /// * → Unfinished: the reading read becomes abandoned. With none, the
  ///   latest finished read does (as the shelf has always stopped it
  ///   counting); with no reads, one abandoned read.
  /// * → To Read or a custom shelf: a reading read with no sessions is
  ///   dropped; one with sessions (or [pendingSession], the one being saved
  ///   with the move) becomes abandoned, with no end.
  ///
  /// Then the changed dates go on the read each field shows: the start on
  /// the current read, else the latest; the finish on the latest finished
  /// read while one is going on, else the latest read. [rating] and [review],
  /// when given, go on the [ReadHistory.rated] read.
  static ReadPlan move(
    BookReadState state, {
    int? shelfId,
    Map<String, String?> dates = const {},
    required DateTime day,
    required DateTime now,
    bool pendingSession = false,
    Object? rating = _keep,
    Object? review = _keep,
  }) {
    final created = now.toIso8601String();
    final dayIso = DateTime(day.year, day.month, day.day).toIso8601String();
    final hadReads = state.reads.isNotEmpty;
    var reads = ReadHistory.ordered(state.reads);
    final from = state.shelfId;
    final moving = shelfId != null && shelfId != from;
    final pickedStart = dates.containsKey('date_started');
    final pickedFinish = dates.containsKey('date_finished');

    Read newRead(int status, {String? started, String? finished}) => Read(
          bookId: state.bookId,
          status: status,
          startedAt: started,
          finishedAt: finished,
          createdAt: created,
        );

    void replace(Read old, Read updated) {
      final i = reads.indexWhere((r) => identical(r, old));
      reads[i] = updated;
    }

    bool hasSessions(Read r) =>
        r.id != null && state.sessions.any((s) => s.readId == r.id);

    if (moving) {
      final cur = ReadHistory.current(reads);
      final latest = reads.isEmpty ? null : reads.last;
      switch (shelfId) {
        case Shelf.currentlyReading:
          if (cur == null) {
            reads.add(newRead(ReadStatus.reading,
                started: pickedStart
                    ? dates['date_started']
                    : firstSessionSince(state, reads)?.toIso8601String() ??
                        dayIso));
          }
        case Shelf.finished:
          if (cur != null) {
            replace(
                cur,
                cur.copyWith(
                  status: ReadStatus.finished,
                  finishedAt: pickedFinish ? dates['date_finished'] : null,
                ));
          } else if (latest == null) {
            reads.add(newRead(ReadStatus.finished,
                started: pickedStart
                    ? dates['date_started']
                    : _text(state.book['date_started']),
                finished: pickedFinish
                    ? dates['date_finished']
                    : _text(state.book['date_finished'])));
          } else if (latest.isAbandoned) {
            replace(latest, latest.copyWith(status: ReadStatus.finished));
          } else if (pickedFinish &&
              dates['date_finished'] != null &&
              dates['date_finished'] != latest.finishedAt) {
            // Finished before, and finished again now.
            reads.add(
                newRead(ReadStatus.finished, finished: dates['date_finished']));
          }
        case Shelf.unfinished:
          if (cur != null) {
            replace(
                cur,
                cur.copyWith(
                  status: ReadStatus.abandoned,
                  finishedAt: pickedFinish ? dates['date_finished'] : null,
                ));
          } else if (latest == null) {
            reads.add(newRead(ReadStatus.abandoned,
                started: pickedStart
                    ? dates['date_started']
                    : _text(state.book['date_started']),
                finished: pickedFinish
                    ? dates['date_finished']
                    : _text(state.book['date_finished'])));
          } else if (latest.isFinished) {
            replace(latest, latest.copyWith(status: ReadStatus.abandoned));
          }
        default:
          if (cur != null) {
            if (hasSessions(cur) || pendingSession) {
              replace(cur, cur.copyWith(status: ReadStatus.abandoned));
            } else {
              reads.remove(cur);
            }
          }
      }
      reads = ReadHistory.ordered(reads);
    }

    if (reads.isEmpty && dates.isNotEmpty) {
      // Dates on a book with no reads: make them the way a row with those
      // dates would have them, on the shelf the book stays on.
      final row = {
        ...state.book,
        ...dates,
        'shelf_id': moving ? shelfId : from,
      };
      reads = ReadsFromBookRow.derive(row, const [], now: now).reads;
    } else if (reads.isNotEmpty) {
      if (pickedStart) {
        final owner = ReadHistory.current(reads) ?? reads.last;
        if (owner.startedAt != dates['date_started']) {
          replace(owner, owner.copyWith(startedAt: dates['date_started']));
        }
      }
      if (pickedFinish) {
        final latest = reads.last;
        final owner =
            latest.isReading ? ReadHistory.lastFinished(reads) : latest;
        final value = dates['date_finished'];
        if (owner != null && owner.finishedAt != value) {
          replace(owner, owner.copyWith(finishedAt: value));
        } else if (owner == null && value != null) {
          // A finish date on a book being read for the first time: a read
          // already done, as a row like that has always meant.
          reads.insert(0, newRead(ReadStatus.finished, finished: value));
        }
      }
      reads = ReadHistory.ordered(reads);
    }

    final bookWrites = <String, Object?>{};
    final ratingValue = identical(rating, _keep) ? null : rating as double?;
    final reviewValue = identical(review, _keep) ? null : review as String?;
    if (reads.isEmpty) {
      if (!identical(rating, _keep)) bookWrites['rating'] = ratingValue;
      if (!identical(review, _keep)) bookWrites['user_review'] = reviewValue;
    } else {
      final rated = ReadHistory.rated(reads)!;
      var updated = rated;
      if (!hadReads) {
        // The book's first read takes the rating it already had.
        updated = updated.copyWith(
          rating: _double(state.book['rating']),
          review: _text(state.book['user_review']),
        );
      }
      if (!identical(rating, _keep)) {
        updated = updated.copyWith(rating: ratingValue);
      }
      if (!identical(review, _keep)) {
        updated = updated.copyWith(review: reviewValue);
      }
      if (!identical(updated, rated)) replace(rated, updated);
    }

    return ReadPlan(
      reads: reads,
      sessionReads: ReadPlan.assignSessions(reads, state.sessions),
      shelfId: moving ? shelfId : null,
      bookWrites: bookWrites,
    );
  }

  /// The book form's save: its shelf, dates, rating and review, as values
  /// the reader entered. Only what differs from the book is applied.
  static ReadPlan formEdit(
    BookReadState state, {
    required int? shelfId,
    required String? started,
    required String? finished,
    required double? rating,
    required String? review,
    required DateTime day,
    required DateTime now,
  }) {
    final book = state.book;
    final dates = <String, String?>{
      if (_text(started) != _text(book['date_started']))
        'date_started': _text(started),
      if (_text(finished) != _text(book['date_finished']))
        'date_finished': _text(finished),
    };
    // A blank review is none, as the rating sheet stores it.
    final text = _text(review?.trim());
    return move(
      state,
      shelfId: shelfId,
      dates: dates,
      day: day,
      now: now,
      rating: rating != _double(book['rating']) ? rating : _keep,
      review: text != _text(book['user_review']) ? text : _keep,
    );
  }

  /// Edits read [readId] from the book's reading history: its dates and,
  /// for one that has ended, whether it was finished or given up, and its
  /// rating. Its sessions stay with it. When the edit changes which read is
  /// the latest, or how the latest ended, the shelf follows (see
  /// [_shelfAfter]). [problem] says whether the dates hold together.
  static ReadPlan edit(
    BookReadState state,
    int readId, {
    required String? startedAt,
    required String? finishedAt,
    int? status,
    required double? rating,
  }) {
    final reads = [...state.reads];
    final i = reads.indexWhere((r) => r.id == readId);
    if (i < 0) return ReadPlan(reads: ReadHistory.ordered(reads));
    final old = reads[i];
    reads[i] = old.copyWith(
      startedAt: _text(startedAt),
      // A read going on has no end.
      finishedAt: old.isReading ? null : _text(finishedAt),
      status: old.isReading || status == null || !ReadStatus.isEnded(status)
          ? old.status
          : status,
      rating: rating,
    );
    final ordered = ReadHistory.ordered(reads);
    return ReadPlan(reads: ordered, shelfId: _shelfAfter(state, ordered));
  }

  /// Why [startedAt] and [finishedAt] can't be one read's, or null when
  /// they can. Only an end before the start is refused: dates that put the
  /// read before or after another just reorder the history.
  static String? problem({
    required String? startedAt,
    required String? finishedAt,
  }) {
    final start = ReadHistory.dayOf(startedAt);
    final end = ReadHistory.dayOf(finishedAt);
    if (start != null && end != null && end.isBefore(start)) {
      return "It can't end before it started.";
    }
    return null;
  }

  /// Deletes read [readId] and every session logged in it — the read never
  /// happened. The book shows the read before it; with none left, it goes
  /// back to To Read with no dates, rating or review.
  static ReadPlan delete(BookReadState state, int readId) {
    final reads = ReadHistory.ordered(state.reads.where((r) => r.id != readId));
    final deleted = {
      for (final s in state.sessions)
        if (s.readId == readId) s.id,
    };
    return ReadPlan(
      reads: reads,
      deletedSessions: deleted,
      shelfId: _shelfAfter(state, reads),
      bookWrites: reads.isEmpty
          ? {for (final c in BookMirror.columns) c: null}
          : const {},
    );
  }

  /// The shelf a book needs once its reads are [reads], or null to leave it.
  /// Reading, Finished and Unfinished show the latest read — going on,
  /// finished, given up — so they follow it; To Read and custom shelves say
  /// nothing about the reads and stay.
  static int? _shelfAfter(BookReadState state, List<Read> reads) {
    final from = state.shelfId;
    const shown = {Shelf.currentlyReading, Shelf.finished, Shelf.unfinished};
    final latest = reads.isEmpty ? null : reads.last;
    final int to;
    if (latest == null) {
      if (!shown.contains(from)) return null;
      to = Shelf.wantToRead;
    } else if (latest.isReading) {
      to = Shelf.currentlyReading;
    } else if (!shown.contains(from)) {
      return null;
    } else {
      to = latest.isFinished ? Shelf.finished : Shelf.unfinished;
    }
    return to == from ? null : to;
  }

  /// The day of the first session of the read going on now, or about to
  /// start: the book's earliest session after its last ended read. A read
  /// that ended without a date — given up on, as a shelf move leaves it —
  /// ends on its last session (else its start), so its own sessions aren't
  /// taken for the start of the next. [reads] defaults to the book's.
  static DateTime? firstSessionSince(BookReadState state, [List<Read>? reads]) {
    DateTime? lastEnd;
    for (final r in reads ?? state.reads) {
      if (!r.isEnded) continue;
      var end = ReadHistory.dayOf(r.finishedAt);
      if (end == null) {
        for (final s in state.sessions) {
          if (s.readId == null || s.readId != r.id) continue;
          final d = ReadHistory.dayOf(s.date);
          if (d != null && (end == null || d.isAfter(end))) end = d;
        }
        end ??= ReadHistory.dayOf(r.startedAt);
      }
      if (end != null && (lastEnd == null || end.isAfter(lastEnd))) {
        lastEnd = end;
      }
    }
    DateTime? first;
    for (final s in state.sessions) {
      final d = ReadHistory.dayOf(s.date);
      if (d == null || (lastEnd != null && !d.isAfter(lastEnd))) continue;
      if (first == null || d.isBefore(first)) first = d;
    }
    return first;
  }

  static String? _text(Object? v) {
    final s = v?.toString();
    return s == null || s.isEmpty ? null : s;
  }

  static double? _double(Object? v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
}
