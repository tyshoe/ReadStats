import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_state.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/domain/read_moves.dart';
import 'package:read_stats/domain/read_plan.dart';
import 'package:read_stats/domain/reading_activity.dart';

/// Editing and deleting reads from a book's reading history (`ReadMoves.edit`
/// and `ReadMoves.delete`), applied as the database applies a plan and then
/// checked with `ReadIntegrity`; and the feed's entries for each read.
void main() {
  Read read(int id, int status, String? start, String? end, {double? rating}) =>
      Read(
        id: id,
        bookId: 1,
        status: status,
        startedAt: start,
        finishedAt: end,
        rating: rating,
        createdAt: '2026-01-01T00:00:00.000',
      );

  /// A book read twice and being read a third time: sessions 1–2 in the
  /// first read, 3 in the second, 4–5 in the third.
  BookReadState rereading() {
    final reads = [
      read(1, ReadStatus.finished, '2024-03-01', '2024-03-20', rating: 3),
      read(2, ReadStatus.finished, '2025-06-01', '2025-06-10', rating: 5),
      read(3, ReadStatus.reading, '2026-11-24', null),
    ];
    return BookReadState(
      book: {
        'id': 1,
        'shelf_id': Shelf.currentlyReading,
        ...?BookMirror.of(reads),
      },
      reads: reads,
      sessions: [
        (id: 1, date: '2024-03-02', readId: 1),
        (id: 2, date: '2024-03-19', readId: 1),
        (id: 3, date: '2025-06-05', readId: 2),
        (id: 4, date: '2026-11-25', readId: 3),
        (id: 5, date: '2026-12-01', readId: 3),
      ],
    );
  }

  /// Applies [plan] to [state] as `_applyReadPlan` does, checks it, and
  /// returns the book as it then is.
  BookReadState apply(BookReadState state, ReadPlan plan) {
    final sessions = [
      for (final s in state.sessions)
        if (!plan.deletedSessions.contains(s.id)) s,
    ];
    final book = {
      ...state.book,
      ...plan.bookWrites,
      ...?BookMirror.of(plan.reads),
      'shelf_id': ?plan.shelfId,
    };
    final after = BookReadState(book: book, reads: plan.reads, sessions: sessions);
    expect(
      ReadIntegrity.check(book, plan.reads, [
        for (final s in sessions) (id: s.id, readId: s.readId),
      ]),
      isEmpty,
    );
    return after;
  }

  group('deleting a read', () {
    test('takes its sessions with it, and nothing else', () {
      final after = apply(rereading(), ReadMoves.delete(rereading(), 2));
      expect([for (final r in after.reads) r.id], [1, 3]);
      expect([for (final s in after.sessions) s.id], [1, 2, 4, 5]);
      expect(after.book['shelf_id'], Shelf.currentlyReading);
      // The rating shown is now the first read's.
      expect(after.book['rating'], 3);
    });

    test('the one going on puts the book back on the shelf of the last', () {
      final after = apply(rereading(), ReadMoves.delete(rereading(), 3));
      expect(after.book['shelf_id'], Shelf.finished);
      expect(after.book['date_started'], '2025-06-01');
      expect(after.book['date_finished'], '2025-06-10');
      expect([for (final s in after.sessions) s.id], [1, 2, 3]);
    });

    test('the last finish, when the one before was given up: Unfinished', () {
      final reads = [
        read(1, ReadStatus.abandoned, '2024-03-01', '2024-03-05'),
        read(2, ReadStatus.finished, '2025-06-01', '2025-06-10'),
      ];
      final state = BookReadState(
        book: {'id': 1, 'shelf_id': Shelf.finished, ...?BookMirror.of(reads)},
        reads: reads,
      );
      final after = apply(state, ReadMoves.delete(state, 2));
      expect(after.book['shelf_id'], Shelf.unfinished);
    });

    test('the only read: back to To Read, with nothing on the row', () {
      final reads = [read(1, ReadStatus.finished, '2024-03-01', '2024-03-20', rating: 4)];
      final state = BookReadState(
        book: {'id': 1, 'shelf_id': Shelf.finished, ...?BookMirror.of(reads)},
        reads: reads,
        sessions: const [(id: 1, date: '2024-03-02', readId: 1)],
      );
      final after = apply(state, ReadMoves.delete(state, 1));
      expect(after.book['shelf_id'], Shelf.wantToRead);
      expect(after.book['date_finished'], isNull);
      expect(after.book['rating'], isNull);
      expect(after.sessions, isEmpty);
    });

    test('a To Read book stays on To Read', () {
      final reads = [
        read(1, ReadStatus.finished, '2024-03-01', '2024-03-20'),
        read(2, ReadStatus.abandoned, '2025-06-01', null),
      ];
      final state = BookReadState(
        book: {'id': 1, 'shelf_id': Shelf.wantToRead, ...?BookMirror.of(reads)},
        reads: reads,
      );
      final after = apply(state, ReadMoves.delete(state, 2));
      expect(after.book['shelf_id'], Shelf.wantToRead);
    });
  });

  group('editing a read', () {
    test("an old read's dates and rating, leaving the book as it was", () {
      final state = rereading();
      final after = apply(
          state,
          ReadMoves.edit(state, 1,
              startedAt: '2024-02-01', finishedAt: '2024-02-20', rating: 4));
      final first = after.reads.firstWhere((r) => r.id == 1);
      expect((first.startedAt, first.finishedAt, first.rating),
          ('2024-02-01', '2024-02-20', 4.0));
      expect(after.book['shelf_id'], Shelf.currentlyReading);
      expect(after.book['rating'], 5);
      expect(after.sessions, state.sessions);
    });

    test('a read going on keeps no end and its status', () {
      final state = rereading();
      final after = apply(
          state,
          ReadMoves.edit(state, 3,
              startedAt: '2026-11-20',
              finishedAt: '2026-12-01',
              status: ReadStatus.finished,
              rating: null));
      final current = after.reads.last;
      expect((current.status, current.startedAt, current.finishedAt),
          (ReadStatus.reading, '2026-11-20', null));
    });

    test('the latest finish marked did-not-finish moves the shelf', () {
      final reads = [
        read(1, ReadStatus.finished, '2024-03-01', '2024-03-20'),
        read(2, ReadStatus.finished, '2025-06-01', '2025-06-10'),
      ];
      final state = BookReadState(
        book: {'id': 1, 'shelf_id': Shelf.finished, ...?BookMirror.of(reads)},
        reads: reads,
      );
      var after = apply(
          state,
          ReadMoves.edit(state, 2,
              startedAt: '2025-06-01',
              finishedAt: '2025-06-10',
              status: ReadStatus.abandoned,
              rating: null));
      expect(after.book['shelf_id'], Shelf.unfinished);
      // An older read's ending says nothing about the shelf.
      after = apply(
          after,
          ReadMoves.edit(after, 1,
              startedAt: '2024-03-01',
              finishedAt: '2024-03-20',
              status: ReadStatus.abandoned,
              rating: null));
      expect(after.book['shelf_id'], Shelf.unfinished);
    });

    test('dates that reorder the history move the shelf to the new latest', () {
      final reads = [
        read(1, ReadStatus.abandoned, '2024-03-01', '2024-03-05'),
        read(2, ReadStatus.finished, '2025-06-01', '2025-06-10'),
      ];
      final state = BookReadState(
        book: {'id': 1, 'shelf_id': Shelf.finished, ...?BookMirror.of(reads)},
        reads: reads,
      );
      final after = apply(
          state,
          ReadMoves.edit(state, 1,
              startedAt: '2026-01-01', finishedAt: '2026-01-05', rating: null));
      expect([for (final r in after.reads) r.id], [2, 1]);
      expect(after.book['shelf_id'], Shelf.unfinished);
    });

    test('an end before the start is refused', () {
      expect(
          ReadMoves.problem(startedAt: '2025-06-10', finishedAt: '2025-06-01'),
          isNotNull);
      expect(
          ReadMoves.problem(
              startedAt: '2025-06-10T20:00', finishedAt: '2025-06-10T08:00'),
          isNull);
      expect(ReadMoves.problem(startedAt: null, finishedAt: '2025-06-01'),
          isNull);
    });
  });

  group('reads on book rows', () {
    test('parse back into reads', () {
      final reads = ReadState.readsOf({
        'id': 7,
        ReadState.readsColumn: '4|2|2024-03-01||2024-01-01;9|1|2026-11-24||x',
      })!;
      expect([for (final r in reads) (r.id, r.bookId, r.status, r.startedAt, r.finishedAt)], [
        (4, 7, ReadStatus.finished, '2024-03-01', null),
        (9, 7, ReadStatus.reading, '2026-11-24', null),
      ]);
      expect(ReadState.readsOf({'id': 7, ReadState.readsColumn: null}), isEmpty);
      expect(ReadState.readsOf({'id': 7}), isNull);
    });
  });

  group('the activity feed', () {
    Map<String, dynamic> book(String reads, String finished, int shelf) => {
          'id': 1,
          'title': 'A',
          'shelf_id': shelf,
          'date_added': '2024-01-01T09:00',
          ReadState.readsColumn: reads,
          ReadState.column: finished,
        };

    test('has every start and finish, the later ones as "again"', () {
      final entries = ReadingActivity.build(books: [
        book(
            '1|2|2024-03-01||;2|2|2025-06-01||;3|1|2026-11-24||',
            '1|2024-03-01|2024-03-20|;2|2025-06-01|2025-06-10|',
            Shelf.currentlyReading),
      ], sessions: const []);
      expect(
          [
            for (final e in entries)
              if (const {ActivityKind.started, ActivityKind.finished}
                  .contains(e.kind))
                (e.kind, e.date.year, e.again)
          ],
          [
            (ActivityKind.started, 2026, true),
            (ActivityKind.finished, 2025, true),
            (ActivityKind.started, 2025, true),
            (ActivityKind.finished, 2024, false),
            (ActivityKind.started, 2024, false),
          ]);
    });

    test('a read given up on is set aside on its last session', () {
      final entries = ReadingActivity.build(books: [
        book('1|3|2024-03-01||;2|2|2025-06-01|2025-06-10|',
            '2|2025-06-01|2025-06-10|', Shelf.finished),
      ], sessions: const [
        {'book_id': 1, 'read_id': 1, 'date': '2024-03-04T20:00'},
        {'book_id': 1, 'read_id': 2, 'date': '2025-06-09T20:00'},
      ]);
      final setAside =
          entries.where((e) => e.kind == ActivityKind.setAside).toList();
      expect(setAside.single.date, DateTime(2024, 3, 4, 20));
      expect(
          entries.firstWhere((e) => e.kind == ActivityKind.finished).again,
          isTrue);
    });
  });
}
