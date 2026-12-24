import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/domain/read_moves.dart';
import 'package:read_stats/domain/read_plan.dart';
import 'package:read_stats/domain/reads_from_book_row.dart';

/// What the app's shelf and date controls do to a book's reads
/// (`ReadMoves`), each step applied the way the database applies a plan and
/// then checked with `ReadIntegrity`.
void main() {
  final now = DateTime(2026, 12, 9, 10);
  final today = DateTime(2026, 12, 9);
  String iso(DateTime d) => d.toIso8601String();

  /// A book as stored, with the next free ids.
  late BookReadState state;
  var nextRead = 1;
  var nextSession = 1;

  /// Applies [plan] as `_applyReadPlan` does, and checks the result.
  void apply(ReadPlan plan) {
    final stored = [
      for (final r in plan.reads)
        r.id == null ? r.copyWith(id: nextRead++) : r,
    ];
    final sessions = [
      for (final s in state.sessions)
        if (plan.sessionReads[s.id] case final i?)
          (id: s.id, date: s.date, readId: stored[i].id)
        else if (stored.any((r) => r.id == s.readId))
          s
        else
          (id: s.id, date: s.date, readId: null),
    ];
    final book = {
      ...state.book,
      ...plan.bookWrites,
      ...?BookMirror.of(stored),
      'shelf_id': ?plan.shelfId,
    };
    state = BookReadState(book: book, reads: stored, sessions: sessions);
    final problems = ReadIntegrity.check(book, stored, [
      for (final s in sessions) (id: s.id, readId: s.readId),
    ]);
    expect(problems, isEmpty);
  }

  /// A new book on [shelf] from [row], made as `insertBook` makes it.
  void addBook(int shelf, {String? started, String? finished, double? rating}) {
    nextRead = 1;
    nextSession = 1;
    final book = {
      'id': 1,
      'shelf_id': shelf,
      'date_started': started,
      'date_finished': finished,
      'rating': rating,
      'user_review': null,
    };
    state = BookReadState(book: book, reads: const []);
    apply(ReadsFromBookRow.derive(book, const [], now: now));
  }

  /// Logs a session on [day] the way `_insertSession` does.
  void logSession(DateTime day) {
    final read = ReadHistory.forSession(state.reads, iso(day));
    state = BookReadState(book: state.book, reads: state.reads, sessions: [
      ...state.sessions,
      (id: nextSession++, date: iso(day), readId: read?.id),
    ]);
  }

  void move(int? shelf,
      {Map<String, String?> dates = const {},
      DateTime? day,
      bool pending = false}) {
    apply(ReadMoves.move(state,
        shelfId: shelf,
        dates: dates,
        day: day ?? today,
        now: now,
        pendingSession: pending));
  }

  List<(int, String?, String?)> shape() => [
        for (final r in ReadHistory.ordered(state.reads))
          (r.status, r.startedAt, r.finishedAt),
      ];

  final oct4 = iso(DateTime(2026, 10, 4));
  final oct17 = iso(DateTime(2026, 10, 17));
  final dec7 = iso(DateTime(2026, 12, 7));
  final dec9 = iso(today);

  group('to Reading', () {
    test('a To Read book starts a read on the start the page filled', () {
      addBook(Shelf.wantToRead);
      move(Shelf.currentlyReading, dates: {'date_started': dec9});
      expect(shape(), [(ReadStatus.reading, dec9, null)]);
      expect(state.book['shelf_id'], Shelf.currentlyReading);
    });

    test('a finished book starts a reread; the earlier read keeps its dates',
        () {
      addBook(Shelf.finished, started: oct4, finished: oct17, rating: 4.5);
      move(Shelf.currentlyReading);
      expect(shape(), [
        (ReadStatus.finished, oct4, oct17),
        (ReadStatus.reading, dec9, null),
      ]);
      // The book still shows the earlier finish, and its rating.
      expect(state.book['date_finished'], oct17);
      expect(state.book['date_started'], dec9);
      expect(state.book['rating'], 4.5);
    });

    test("a reread's start is its first session after the last read", () {
      addBook(Shelf.finished, started: oct4, finished: oct17);
      // Logged while still on Finished — the session lands in the old read.
      logSession(DateTime(2026, 11, 20, 21));
      move(Shelf.currentlyReading);
      expect(shape().last,
          (ReadStatus.reading, iso(DateTime(2026, 11, 20)), null));
      // It stays where it was put; moving it is the reader's to do.
      expect(state.sessions.single.readId, state.reads.first.id);
    });

    test("read again after giving up with no end date starts on the day, "
        "not on the given-up read's first session", () {
      addBook(Shelf.currentlyReading, started: oct4);
      logSession(DateTime(2026, 10, 5, 20));
      logSession(DateTime(2026, 10, 9, 20));
      // Unfinished from a shelf move leaves no end date.
      move(Shelf.unfinished);
      expect(shape(), [(ReadStatus.abandoned, oct4, null)]);
      move(Shelf.currentlyReading);
      expect(shape(), [
        (ReadStatus.abandoned, oct4, null),
        (ReadStatus.reading, dec9, null),
      ]);
      // The given-up read keeps its sessions.
      expect(state.sessions.every((s) => s.readId == state.reads.first.id),
          isTrue);
    });

    test('firstSessionSince ends an undated given-up read on its last session',
        () {
      addBook(Shelf.currentlyReading, started: oct4);
      logSession(DateTime(2026, 10, 5, 20));
      move(Shelf.unfinished);
      expect(ReadMoves.firstSessionSince(state), isNull);
    });
  });

  group('to Finished', () {
    test('the reading read finishes on the date the page set', () {
      addBook(Shelf.currentlyReading, started: oct4);
      logSession(DateTime(2026, 10, 5, 20));
      move(Shelf.finished, dates: {'date_finished': dec7});
      expect(shape(), [(ReadStatus.finished, oct4, dec7)]);
      expect(state.sessions.single.readId, state.reads.single.id);
    });

    test('a reread finishes as a second finished read', () {
      addBook(Shelf.finished, started: oct4, finished: oct17);
      move(Shelf.currentlyReading, dates: const {}, day: DateTime(2026, 12, 1));
      logSession(DateTime(2026, 12, 2, 20));
      move(Shelf.finished, dates: {'date_finished': dec7});
      expect(shape(), [
        (ReadStatus.finished, oct4, oct17),
        (ReadStatus.finished, iso(DateTime(2026, 12, 1)), dec7),
      ]);
      expect(state.book['date_finished'], dec7);
      expect(state.sessions.single.readId, state.reads.last.id);
    });

    test('with no date set, the read is finished undated', () {
      addBook(Shelf.currentlyReading, started: oct4);
      move(Shelf.finished);
      expect(shape(), [(ReadStatus.finished, oct4, null)]);
    });

    test('an abandoned read becomes finished', () {
      addBook(Shelf.unfinished, started: oct4, finished: oct17);
      move(Shelf.finished, dates: {'date_finished': dec9});
      expect(shape(), [(ReadStatus.finished, oct4, dec9)]);
    });

    test('want to reread → Finished with a new date: read again', () {
      addBook(Shelf.finished, started: oct4, finished: oct17);
      move(Shelf.wantToRead);
      expect(shape(), [(ReadStatus.finished, oct4, oct17)]);
      move(Shelf.finished, dates: {'date_finished': dec9});
      expect(shape(), [
        (ReadStatus.finished, oct4, oct17),
        (ReadStatus.finished, null, dec9),
      ]);
    });

    test('want to reread → Finished with no new date: nothing new', () {
      addBook(Shelf.finished, started: oct4, finished: oct17);
      move(Shelf.wantToRead);
      move(Shelf.finished);
      expect(shape(), [(ReadStatus.finished, oct4, oct17)]);
    });

    test('a book with no reads gets one finished read', () {
      addBook(Shelf.wantToRead, rating: 3.0);
      move(Shelf.finished, dates: {'date_started': dec9, 'date_finished': dec9});
      expect(shape(), [(ReadStatus.finished, dec9, dec9)]);
      // The rating it had goes with it.
      expect(state.reads.single.rating, 3.0);
      expect(state.book['rating'], 3.0);
    });
  });

  group('to Unfinished', () {
    test('the reading read is abandoned', () {
      addBook(Shelf.currentlyReading, started: oct4);
      move(Shelf.unfinished);
      expect(shape(), [(ReadStatus.abandoned, oct4, null)]);
    });

    test("a finished book's last read is abandoned (it stops counting)", () {
      addBook(Shelf.finished, started: oct4, finished: oct17);
      move(Shelf.unfinished);
      expect(shape(), [(ReadStatus.abandoned, oct4, oct17)]);
    });

    test('a reread given up on: the earlier read stays finished', () {
      addBook(Shelf.finished, started: oct4, finished: oct17);
      move(Shelf.currentlyReading, day: DateTime(2026, 12, 1));
      move(Shelf.unfinished);
      expect(shape(), [
        (ReadStatus.finished, oct4, oct17),
        (ReadStatus.abandoned, iso(DateTime(2026, 12, 1)), null),
      ]);
    });
  });

  group('to To Read', () {
    test('a reading read with no sessions is dropped', () {
      addBook(Shelf.wantToRead);
      move(Shelf.currentlyReading, dates: {'date_started': dec9});
      move(Shelf.wantToRead);
      expect(shape(), isEmpty);
    });

    test('a reading read with sessions is kept, abandoned', () {
      addBook(Shelf.currentlyReading, started: oct4);
      logSession(DateTime(2026, 10, 5, 20));
      move(Shelf.wantToRead);
      expect(shape(), [(ReadStatus.abandoned, oct4, null)]);
      expect(state.sessions.single.readId, state.reads.single.id);
    });

    test('the session saved with the move counts as one', () {
      addBook(Shelf.wantToRead);
      move(Shelf.currentlyReading, dates: {'date_started': dec9});
      move(Shelf.wantToRead, pending: true);
      expect(shape(), [(ReadStatus.abandoned, dec9, null)]);
    });
  });

  group('dates without a move', () {
    test('the start goes on the current read', () {
      addBook(Shelf.finished, started: oct4, finished: oct17);
      move(Shelf.currentlyReading, day: DateTime(2026, 12, 1));
      move(null, dates: {'date_started': dec7});
      expect(shape().last, (ReadStatus.reading, dec7, null));
      expect(shape().first, (ReadStatus.finished, oct4, oct17));
    });

    test("the finish goes on the read the field shows: the earlier read's",
        () {
      addBook(Shelf.finished, started: oct4, finished: oct17);
      move(Shelf.currentlyReading, day: DateTime(2026, 12, 1));
      move(null, dates: {'date_finished': dec7});
      expect(shape().first, (ReadStatus.finished, oct4, dec7));
    });

    test('a finish date on a first read in progress: a read already done', () {
      addBook(Shelf.currentlyReading, started: dec7);
      move(null, dates: {'date_finished': oct17});
      expect(shape(), [
        (ReadStatus.finished, null, oct17),
        (ReadStatus.reading, dec7, null),
      ]);
      expect(state.book['date_finished'], oct17);
    });

    test('dates on a book with no reads make the reads its row would', () {
      addBook(Shelf.wantToRead);
      move(null, dates: {'date_started': oct4});
      expect(shape(), [(ReadStatus.abandoned, oct4, null)]);
      expect(state.book['shelf_id'], Shelf.wantToRead);
    });
  });

  group('rating and review', () {
    test('on the earlier read while rereading', () {
      addBook(Shelf.finished, started: oct4, finished: oct17, rating: 3.0);
      move(Shelf.currentlyReading);
      apply(ReadMoves.move(state, rating: 5.0, day: today, now: now));
      expect(state.reads.first.rating, 5.0);
      expect(state.reads.last.rating, isNull);
      expect(state.book['rating'], 5.0);
    });

    test('on the book row when it has no reads', () {
      addBook(Shelf.wantToRead);
      final plan = ReadMoves.move(state, rating: 2.0, review: 'Meh',
          day: today, now: now);
      expect(plan.reads, isEmpty);
      expect(plan.bookWrites, {'rating': 2.0, 'user_review': 'Meh'});
    });

    test('cleared with null', () {
      addBook(Shelf.finished, finished: oct17, rating: 3.0);
      apply(ReadMoves.move(state, rating: null, day: today, now: now));
      expect(state.book['rating'], isNull);
    });
  });

  group('the book form', () {
    test('only what differs is applied', () {
      addBook(Shelf.finished, started: oct4, finished: oct17, rating: 4.0);
      final before = state.reads;
      apply(ReadMoves.formEdit(state,
          shelfId: Shelf.finished,
          started: oct4,
          finished: oct17,
          rating: 4.0,
          review: null,
          day: today,
          now: now));
      expect(state.reads.map((r) => r.toMap().toString()),
          before.map((r) => r.toMap().toString()));
    });

    test('shelf, dates, rating and review together', () {
      addBook(Shelf.currentlyReading, started: oct4);
      apply(ReadMoves.formEdit(state,
          shelfId: Shelf.finished,
          started: oct4,
          finished: dec7,
          rating: 4.5,
          review: '  ',
          day: today,
          now: now));
      expect(shape(), [(ReadStatus.finished, oct4, dec7)]);
      expect(state.book['rating'], 4.5);
      expect(state.book['user_review'], isNull);
    });
  });

  group('ordering', () {
    test('the reading read is last, whatever its dates', () {
      final reads = [
        Read(id: 1, bookId: 1, status: ReadStatus.reading,
            startedAt: '2020-01-01', createdAt: '2026-01-01'),
        Read(id: 2, bookId: 1, status: ReadStatus.finished,
            startedAt: '2025-01-01', finishedAt: '2025-02-01',
            createdAt: '2026-01-01'),
      ];
      expect([for (final r in ReadHistory.ordered(reads)) r.id], [2, 1]);
    });

    test('a read with no dates goes by when it was made', () {
      final reads = [
        Read(id: 2, bookId: 1, status: ReadStatus.finished,
            createdAt: '2026-06-01'),
        Read(id: 1, bookId: 1, status: ReadStatus.finished,
            finishedAt: '2025-02-01', createdAt: '2026-01-01'),
      ];
      expect([for (final r in ReadHistory.ordered(reads)) r.id], [1, 2]);
    });
  });
}
