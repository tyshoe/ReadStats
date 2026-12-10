import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/domain/read_plan.dart';
import 'package:read_stats/domain/reads_from_book_row.dart';

/// Every row in plan §4 becomes the reads it should, its sessions land in the
/// right one, and the book's mirror of those reads is the row it came from —
/// apart from the two changes made on purpose.
void main() {
  final now = DateTime(2026, 12, 9, 10);
  const start = '2025-03-01T20:00:00.000';
  const finish = '2025-03-20T21:00:00.000';

  Map<String, dynamic> row(Object? shelf,
          {String? started, String? finished, Object? rating, String? review}) =>
      {
        'id': 7,
        'shelf_id': shelf,
        'date_started': started,
        'date_finished': finished,
        'rating': rating,
        'user_review': review,
      };

  ReadPlan derive(Map<String, dynamic> book,
          [List<SessionLink> sessions = const []]) =>
      ReadsFromBookRow.derive(book, sessions, now: now);

  List<(int, String?, String?)> shape(ReadPlan p) => [
        for (final r in ReadHistory.ordered(p.reads))
          (r.status, r.startedAt, r.finishedAt),
      ];

  List<Read> stored(ReadPlan p) => [
        for (final (i, r) in p.reads.indexed) r.copyWith(id: 100 + i),
      ];

  group('each row', () {
    for (final shelf in [Shelf.wantToRead, 9]) {
      test('To Read or custom ($shelf), no dates: no reads', () {
        final p = derive(row(shelf, rating: 4.0));
        expect(p.reads, isEmpty);
        expect(p.shelfId, isNull);
      });
      test('To Read or custom ($shelf), start only: abandoned, no end', () {
        final p = derive(row(shelf, started: start));
        expect(shape(p), [(ReadStatus.abandoned, start, null)]);
        expect(p.shelfId, isNull);
      });
      test('To Read or custom ($shelf) with a finish: finished, to Finished',
          () {
        final p = derive(row(shelf, started: start, finished: finish));
        expect(shape(p), [(ReadStatus.finished, start, finish)]);
        expect(p.shelfId, Shelf.finished);
      });
    }

    test('Reading, no finish: one reading read', () {
      expect(shape(derive(row(Shelf.currentlyReading, started: start))),
          [(ReadStatus.reading, start, null)]);
      expect(shape(derive(row(Shelf.currentlyReading))),
          [(ReadStatus.reading, null, null)]);
    });

    test('Reading with a finish: finished + reading, sessions split', () {
      final sessions = <SessionLink>[
        (id: 1, date: '2025-03-05T20:00:00.000', readId: null),
        (id: 2, date: '2025-03-20T22:00:00.000', readId: null), // finish day
        (id: 3, date: '2025-06-02T20:00:00.000', readId: null),
        (id: 4, date: '2025-06-01T08:00:00.000', readId: null),
        (id: 5, date: '2025-02-01T08:00:00.000', readId: null), // before start
      ];
      final p = derive(
          row(Shelf.currentlyReading, started: start, finished: finish),
          sessions);
      expect(shape(p), [
        (ReadStatus.finished, start, finish),
        // The reread starts on its first session after the finish.
        (ReadStatus.reading, DateTime(2025, 6, 1).toIso8601String(), null),
      ]);
      final finishedIndex = p.reads.indexWhere((r) => r.isFinished);
      final readingIndex = p.reads.indexWhere((r) => r.isReading);
      expect(p.sessionReads, {
        1: finishedIndex,
        2: finishedIndex,
        3: readingIndex,
        4: readingIndex,
        5: finishedIndex,
      });
    });

    test('Reading with a finish, no later sessions: reread has no start', () {
      final p = derive(
          row(Shelf.currentlyReading, started: start, finished: finish));
      expect(shape(p), [
        (ReadStatus.finished, start, finish),
        (ReadStatus.reading, null, null),
      ]);
    });

    test("Reading with a start after the finish: the start is the reread's",
        () {
      const later = '2025-05-01T00:00:00.000';
      final p = derive(
          row(Shelf.currentlyReading, started: later, finished: finish));
      expect(shape(p), [
        (ReadStatus.finished, null, finish),
        (ReadStatus.reading, later, null),
      ]);
    });

    test('Finished, with or without dates: one finished read', () {
      expect(shape(derive(row(Shelf.finished, started: start, finished: finish))),
          [(ReadStatus.finished, start, finish)]);
      expect(shape(derive(row(Shelf.finished))),
          [(ReadStatus.finished, null, null)]);
      expect(derive(row(Shelf.finished)).shelfId, isNull);
    });

    test('Unfinished, with or without dates: one abandoned read', () {
      expect(
          shape(derive(row(Shelf.unfinished, started: start, finished: finish))),
          [(ReadStatus.abandoned, start, finish)]);
      expect(shape(derive(row(Shelf.unfinished))),
          [(ReadStatus.abandoned, null, null)]);
    });

    test('a start after the finish is kept as it is', () {
      const later = '2025-04-01T00:00:00.000';
      expect(shape(derive(row(Shelf.finished, started: later, finished: finish))),
          [(ReadStatus.finished, later, finish)]);
    });

    test('ids and shelves as strings', () {
      final book = {...row('3', started: start, finished: finish), 'id': 7};
      expect(shape(derive(book)), [(ReadStatus.finished, start, finish)]);
    });
  });

  group('rating and review', () {
    test('on the only read', () {
      final p = derive(row(Shelf.finished,
          finished: finish, rating: 4.5, review: 'Good'));
      expect((p.reads.single.rating, p.reads.single.review), (4.5, 'Good'));
    });

    test('on the earlier read of a reread in progress', () {
      final p = derive(row(Shelf.currentlyReading,
          started: start, finished: finish, rating: 3.0, review: 'Fine'));
      final finished = p.reads.firstWhere((r) => r.isFinished);
      final reading = p.reads.firstWhere((r) => r.isReading);
      expect((finished.rating, finished.review), (3.0, 'Fine'));
      expect((reading.rating, reading.review), (null, null));
    });

    test('0 stars is a rating', () {
      final p = derive(row(Shelf.unfinished, rating: 0));
      expect(p.reads.single.rating, 0);
    });
  });

  group('mirror of the derived reads', () {
    const later = '2025-06-01T20:00:00.000';
    final cases = <(String, Map<String, dynamic>, List<SessionLink>)>[
      ('To Read, start only', row(Shelf.wantToRead, started: start), []),
      ('To Read, finish', row(Shelf.wantToRead, started: start, finished: finish), []),
      ('Reading', row(Shelf.currentlyReading, started: start, rating: 2.0), []),
      ('Finished', row(Shelf.finished, started: start, finished: finish, rating: 5.0, review: 'x'), []),
      ('Finished undated', row(Shelf.finished), []),
      ('Unfinished', row(Shelf.unfinished, started: start, finished: finish, rating: 0), []),
      ('Reread, start after finish', row(Shelf.currentlyReading, started: later, finished: finish, rating: 4.0), []),
    ];
    for (final (name, book, sessions) in cases) {
      test('$name: the row it came from', () {
        final mirror = BookMirror.of(stored(derive(book, sessions)))!;
        expect(BookMirror.matches(book, mirror), isTrue,
            reason: '$mirror');
      });
    }

    test("reread in progress: only the start moves, to the reread's", () {
      final book = row(Shelf.currentlyReading,
          started: start, finished: finish, rating: 4.0);
      final mirror = BookMirror.of(stored(derive(book, [
        (id: 1, date: '2025-06-03T20:00:00.000', readId: null),
      ])))!;
      expect(mirror, {
        'date_started': DateTime(2025, 6, 3).toIso8601String(),
        'date_finished': finish,
        'rating': 4.0,
        'user_review': null,
      });
    });
  });
}
