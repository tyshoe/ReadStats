import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/imported_reads.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/domain/read_plan.dart';

/// Importers' read history: Goodreads' Read Count adds undated earlier reads
/// without disturbing the dated one, and a Bookmory list of reads replaces a
/// book's reads with the shelf kept in step.
void main() {
  const made = '2026-12-09T10:00:00.000';

  Read read(int status,
          {int? id, String? start, String? end, double? rating, String? review}) =>
      Read(
        id: id,
        bookId: 7,
        status: status,
        startedAt: start,
        finishedAt: end,
        rating: rating,
        review: review,
        createdAt: made,
      );

  Map<String, Object?> mirrorOf(List<Read> reads) => BookMirror.of(reads)!;

  group('Goodreads Read Count', () {
    test('a dated finished read stays the latest; the rest come undated before it', () {
      final row = [
        read(ReadStatus.finished,
            id: 1, start: '2025-09-18', end: '2025-09-18', rating: 4, review: 'Good'),
      ];
      final all = ImportedReads.withEarlierReads(row,
          readCount: 3, shelfId: Shelf.finished);
      expect(all, hasLength(3));
      final o = ReadHistory.ordered(all);
      expect(o.last.id, 1);
      expect(o.take(2).every((r) => r.isFinished && r.startedAt == null && r.finishedAt == null),
          isTrue);
      expect(mirrorOf(all), mirrorOf(row));
    });

    test('an undated finished read stays the one the book shows', () {
      final row = [read(ReadStatus.finished, id: 1, rating: 5)];
      final all = ImportedReads.withEarlierReads(row,
          readCount: 2, shelfId: Shelf.finished);
      expect(ReadHistory.latest(all)!.id, 1);
      expect(mirrorOf(all), mirrorOf(row));
    });

    test('a book being read again keeps its rating on the earlier read', () {
      final row = [read(ReadStatus.reading, id: 1, rating: 3, review: 'Hm')];
      final all = ImportedReads.withEarlierReads(row,
          readCount: 2, shelfId: Shelf.currentlyReading);
      expect(all, hasLength(2));
      final o = ReadHistory.ordered(all);
      expect(o.first.isFinished, isTrue);
      expect(o.first.rating, 3);
      expect(o.first.review, 'Hm');
      expect(o.last.isReading, isTrue);
      expect(o.last.rating, isNull);
      expect(mirrorOf(all)['rating'], 3);
    });

    test('a reread with a Date Read already has two reads', () {
      final row = [
        read(ReadStatus.finished, id: 1, start: '2025-03-25', end: '2025-03-25'),
        read(ReadStatus.reading, id: 2),
      ];
      expect(
          ImportedReads.withEarlierReads(row,
              readCount: 2, shelfId: Shelf.currentlyReading),
          same(row));
      expect(
          ImportedReads.withEarlierReads(row,
              readCount: 3, shelfId: Shelf.currentlyReading),
          hasLength(3));
    });

    test('other shelves, a count of one and no reads change nothing', () {
      final finished = [read(ReadStatus.finished, id: 1)];
      final abandoned = [read(ReadStatus.abandoned, id: 1, start: '2025-01-01')];
      expect(
          ImportedReads.withEarlierReads(finished,
              readCount: 1, shelfId: Shelf.finished),
          same(finished));
      expect(
          ImportedReads.withEarlierReads(abandoned,
              readCount: 2, shelfId: Shelf.unfinished),
          same(abandoned));
      expect(
          ImportedReads.withEarlierReads(const [],
              readCount: 2, shelfId: Shelf.finished),
          isEmpty);
      expect(
          ImportedReads.withEarlierReads(finished,
              readCount: 2, shelfId: Shelf.wantToRead),
          same(finished));
    });

    test('a huge count is capped', () {
      final all = ImportedReads.withEarlierReads(
          [read(ReadStatus.finished, id: 1)],
          readCount: 5000,
          shelfId: Shelf.finished);
      expect(all, hasLength(1 + ImportedReads.maxEarlierReads));
    });
  });

  group('replacing reads', () {
    BookReadState state(int shelf, List<Read> reads,
            [List<SessionLink> sessions = const []]) =>
        BookReadState(
          book: {'id': 7, 'shelf_id': shelf},
          reads: reads,
          sessions: sessions,
        );

    test('Bookmory reads replace the row\'s and the shelf follows', () {
      final current = state(Shelf.finished, [read(ReadStatus.finished, id: 1)]);
      final plan = ImportedReads.plan(current, [
        read(ReadStatus.finished, start: '2024-01-01', end: '2024-01-10'),
        read(ReadStatus.reading, start: '2025-05-01'),
      ]);
      expect(plan.reads, hasLength(2));
      expect(plan.shelfId, Shelf.currentlyReading);
    });

    test('a last read given up on puts a Finished book on Unfinished', () {
      final plan = ImportedReads.plan(state(Shelf.finished, const []), [
        read(ReadStatus.finished, start: '2024-01-01', end: '2024-01-10'),
        read(ReadStatus.abandoned, start: '2025-05-01', end: '2025-05-03'),
      ]);
      expect(plan.shelfId, Shelf.unfinished);
    });

    test('To Read keeps its shelf with an earlier finished read', () {
      final plan = ImportedReads.plan(state(Shelf.wantToRead, const []), [
        read(ReadStatus.finished, start: '2024-01-01', end: '2024-01-10'),
      ]);
      expect(plan.shelfId, isNull);
    });

    test('a shelf already right stays', () {
      final plan = ImportedReads.plan(state(Shelf.finished, const []), [
        read(ReadStatus.finished, start: '2024-01-01', end: '2024-01-10'),
      ]);
      expect(plan.shelfId, isNull);
    });

    test('two reads going on, or none, leave the book as it is', () {
      final mine = [read(ReadStatus.finished, id: 1)];
      final s = state(Shelf.finished, mine);
      expect(ImportedReads.plan(s, const []).reads, same(mine));
      final two = ImportedReads.plan(s, [
        read(ReadStatus.reading),
        read(ReadStatus.reading),
      ]);
      expect(two.reads, same(mine));
      expect(two.shelfId, isNull);
    });

    test('sessions go to the read they fall in', () {
      final plan = ImportedReads.plan(
        state(Shelf.finished, [read(ReadStatus.finished, id: 1)], [
          (id: 10, date: '2024-01-05', readId: 1),
          (id: 11, date: '2025-05-02', readId: 1),
        ]),
        [
          read(ReadStatus.finished, start: '2024-01-01', end: '2024-01-10'),
          read(ReadStatus.reading, start: '2025-05-01'),
        ],
      );
      expect(plan.sessionReads, {10: 0, 11: 1});
    });
  });
}
