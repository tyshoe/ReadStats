import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/ui/pages/sessions/widgets/reading_dates_row.dart';

/// What moving a book to a shelf does to its dates — the rule the session
/// pages and the book page's shelf menu share.
void main() {
  final day = DateTime(2026, 5, 20);
  final otherDay = DateTime(2026, 5, 18);
  final oldStart = DateTime(2025, 1, 3);
  final oldFinish = DateTime(2025, 1, 20);
  final picked = DateTime(2026, 5, 10);

  ReadingDates loaded(int shelf, {DateTime? started, DateTime? finished}) =>
      ReadingDates()..load(started, finished, shelfId: shelf);

  String iso(DateTime d) => d.toIso8601String();

  group('to Finished', () {
    test('from another shelf, with no dates: both are the day', () {
      final d = loaded(Shelf.currentlyReading)..selectShelf(Shelf.finished, day);
      expect((d.started, d.finished), (day, day));
      expect(d.changes, {'date_started': iso(day), 'date_finished': iso(day)});
    });

    test("from another shelf, over an older read's finish: the day", () {
      final d = loaded(Shelf.currentlyReading,
          started: oldStart, finished: oldFinish)
        ..selectShelf(Shelf.finished, day);
      expect((d.started, d.finished), (oldStart, day));
      expect(d.changes, {'date_finished': iso(day)});
    });

    test('from Unfinished with a finish date: the day', () {
      final d = loaded(Shelf.unfinished, started: oldStart, finished: oldFinish)
        ..selectShelf(Shelf.finished, day);
      expect(d.finished, day);
    });

    test('a finish date the reader picked here wins', () {
      final d = loaded(Shelf.currentlyReading, finished: oldFinish)
        ..pickFinished(picked)
        ..selectShelf(Shelf.finished, day);
      expect(d.finished, picked);
      expect(d.changes['date_finished'], iso(picked));
    });

    test('a finish date the reader cleared here is filled, not replaced', () {
      final d = loaded(Shelf.currentlyReading, finished: oldFinish)
        ..clearFinished()
        ..selectShelf(Shelf.finished, day);
      expect(d.finished, day);
    });

    test('already on Finished: dates kept, empty ones filled', () {
      final kept = loaded(Shelf.finished, started: oldStart, finished: oldFinish)
        ..selectShelf(Shelf.finished, day);
      expect((kept.started, kept.finished), (oldStart, oldFinish));
      expect(kept.changes, isEmpty);

      final filled = loaded(Shelf.finished)..selectShelf(Shelf.finished, day);
      expect((filled.started, filled.finished), (day, day));
    });
  });

  group('to Reading', () {
    test('fills an empty start', () {
      final d = loaded(Shelf.wantToRead)
        ..selectShelf(Shelf.currentlyReading, day);
      expect((d.started, d.finished), (day, null));
      expect(d.changes, {'date_started': iso(day)});
    });

    test("a finished book's reread starts on the day; the finish stays", () {
      final d = loaded(Shelf.finished, started: oldStart, finished: oldFinish)
        ..selectShelf(Shelf.currentlyReading, day);
      expect((d.started, d.finished), (day, oldFinish));
      expect(d.changes, {'date_started': iso(day)});
    });
  });

  group('to Unfinished', () {
    test('fills an empty start and keeps the finish', () {
      final d = loaded(Shelf.currentlyReading, finished: oldFinish)
        ..selectShelf(Shelf.unfinished, day);
      expect((d.started, d.finished), (day, oldFinish));
    });
  });

  group('to Want to Read', () {
    test('touches nothing', () {
      final d = loaded(Shelf.currentlyReading)
        ..selectShelf(Shelf.wantToRead, day);
      expect((d.started, d.finished), (null, null));
      expect(d.changes, isEmpty);

      final dated = loaded(Shelf.finished, started: oldStart, finished: oldFinish)
        ..selectShelf(Shelf.wantToRead, day);
      expect((dated.started, dated.finished), (oldStart, oldFinish));
    });
  });

  group('switching shelves on one page', () {
    test('takes back what the earlier switch filled', () {
      final d = loaded(Shelf.currentlyReading, finished: oldFinish)
        ..selectShelf(Shelf.finished, day)
        ..selectShelf(Shelf.currentlyReading, day);
      expect((d.started, d.finished), (day, oldFinish));
      expect(d.changes, {'date_started': iso(day)});

      d.selectShelf(Shelf.wantToRead, day);
      expect((d.started, d.finished), (null, oldFinish));
      expect(d.changes, isEmpty);

      d.selectShelf(Shelf.finished, day);
      expect((d.started, d.finished), (day, day));
    });

    test('back and forth leaves a finished book as it was', () {
      final d = loaded(Shelf.finished, started: oldStart, finished: oldFinish)
        ..selectShelf(Shelf.currentlyReading, day)
        ..selectShelf(Shelf.finished, day);
      expect((d.started, d.finished), (oldStart, oldFinish));
      expect(d.changes, isEmpty);
    });

    test('picked dates survive later switches', () {
      final d = loaded(Shelf.currentlyReading)
        ..pickStarted(picked)
        ..selectShelf(Shelf.finished, day)
        ..selectShelf(Shelf.unfinished, day);
      expect((d.started, d.finished), (picked, null));
    });
  });

  group('moving the session day', () {
    test('moves what the shelf filled, not what the reader picked', () {
      final d = loaded(Shelf.currentlyReading)
        ..pickStarted(picked)
        ..selectShelf(Shelf.finished, day)
        ..moveSessionDay(otherDay);
      expect((d.started, d.finished), (picked, otherDay));
    });

    test("moves the new finish over an older read's date", () {
      final d = loaded(Shelf.currentlyReading, finished: oldFinish)
        ..selectShelf(Shelf.finished, day)
        ..moveSessionDay(otherDay);
      expect(d.finished, otherDay);
    });

    test('does nothing before a shelf is chosen', () {
      final d = loaded(Shelf.currentlyReading, finished: oldFinish)
        ..moveSessionDay(otherDay);
      expect((d.started, d.finished), (null, oldFinish));
      expect(d.changes, isEmpty);
    });
  });

  group("a filled start is the read's first session, if earlier", () {
    final august = DateTime(2026, 5, 2);

    test('to Finished on the book page', () {
      final d = ReadingDates()
        ..load(null, null, shelfId: Shelf.currentlyReading, firstSession: august)
        ..selectShelf(Shelf.finished, day);
      expect((d.started, d.finished), (august, day));
    });

    test('a first session after the day is ignored', () {
      final d = ReadingDates()
        ..load(null, null,
            shelfId: Shelf.wantToRead, firstSession: DateTime(2026, 6, 1))
        ..selectShelf(Shelf.currentlyReading, day);
      expect(d.started, day);
    });

    test('known after the page opened, it redoes the fill', () {
      final d = loaded(Shelf.currentlyReading)..selectShelf(Shelf.finished, day);
      expect(d.started, day);
      d.firstSession = august;
      expect(d.started, august);
    });

    test("a current read's start after the session day is pulled back", () {
      final d = ReadingDates()
        ..load(DateTime(2026, 5, 22), null, shelfId: Shelf.currentlyReading)
        ..selectShelf(Shelf.finished, otherDay);
      expect((d.started, d.finished), (otherDay, otherDay));
    });

    test('not one the reader picked here', () {
      final picked = ReadingDates()
        ..load(DateTime(2026, 5, 22), null, shelfId: Shelf.currentlyReading)
        ..pickStarted(DateTime(2026, 5, 22))
        ..selectShelf(Shelf.finished, otherDay);
      expect(picked.started, DateTime(2026, 5, 22));
    });

    test('onto Reading from another shelf starts a new read on the day', () {
      for (final shelf in [Shelf.finished, Shelf.unfinished, Shelf.wantToRead]) {
        final d = ReadingDates()
          ..load(DateTime(2026, 4, 2), oldFinish, shelfId: shelf)
          ..selectShelf(Shelf.currentlyReading, otherDay);
        expect(d.started, otherDay, reason: 'shelf $shelf');
        // The earlier read's finish stays: the book shows it while reread.
        expect(d.finished, oldFinish, reason: 'shelf $shelf');
        expect(d.changes, {'date_started': iso(otherDay)});
      }
      // Unless picked here.
      final picked = ReadingDates()
        ..load(DateTime(2026, 4, 2), oldFinish, shelfId: Shelf.finished)
        ..pickStarted(DateTime(2026, 5, 1))
        ..selectShelf(Shelf.currentlyReading, otherDay);
      expect(picked.started, DateTime(2026, 5, 1));
    });

    test('a start the book has is kept', () {
      final d = ReadingDates()
        ..load(oldStart, null,
            shelfId: Shelf.currentlyReading, firstSession: august)
        ..selectShelf(Shelf.finished, day);
      expect(d.started, oldStart);
    });

    test('forMove gives the changes for a one-tap move', () {
      final book = {
        'shelf_id': Shelf.currentlyReading,
        'date_started': null,
        'date_finished': null,
      };
      expect(
          ReadingDates.forMove(book, Shelf.finished, DateTime(2026, 5, 20, 15),
              firstSession: august),
          {'date_started': iso(august), 'date_finished': iso(day)});
      expect(ReadingDates.forMove(book, Shelf.wantToRead, day), isEmpty);
    });
  });

  group('picking and clearing', () {
    test('a start after the finish clears the finish', () {
      final d = loaded(Shelf.finished, started: oldStart, finished: oldFinish)
        ..pickStarted(DateTime(2025, 2, 1));
      expect(d.finished, isNull);
      expect(d.changes, {
        'date_started': iso(DateTime(2025, 2, 1)),
        'date_finished': null,
      });
    });

    test("on Reading, a start after the earlier read's finish keeps it", () {
      // A reread: the finish shown is the read before this one's.
      final d = loaded(Shelf.currentlyReading,
          started: picked, finished: oldFinish)
        ..pickStarted(otherDay);
      expect(d.finishIsEarlierRead, isTrue);
      expect(d.finished, oldFinish);
      expect(d.changes, {'date_started': iso(otherDay)});
    });

    test('moving a finished book onto Reading keeps its finish on a new start',
        () {
      final d = loaded(Shelf.finished, started: oldStart, finished: oldFinish)
        ..selectShelf(Shelf.currentlyReading, day)
        ..pickStarted(otherDay);
      expect(d.finished, oldFinish);
      expect(d.changes, {'date_started': iso(otherDay)});
    });

    test('moving a reread onto Finished makes the finish its own again', () {
      final d = loaded(Shelf.currentlyReading,
          started: picked, finished: oldFinish)
        ..selectShelf(Shelf.finished, day);
      expect(d.finishIsEarlierRead, isFalse);
      d.pickStarted(DateTime(2026, 5, 25));
      expect(d.finished, isNull);
    });

    test('changes holds only what differs from the book', () {
      final d = loaded(Shelf.finished, started: oldStart, finished: oldFinish)
        ..pickFinished(oldFinish);
      expect(d.changes, isEmpty);
      d.clearStarted();
      expect(d.changes, {'date_started': null});
    });
  });

  group('the fields name the reads on a reread', () {
    Read read(int id, int status, String start, String? end) => Read(
          id: id,
          bookId: 1,
          status: status,
          startedAt: start,
          finishedAt: end,
          createdAt: '2026-01-01T00:00:00.000',
        );
    final first = read(1, ReadStatus.finished, '2025-01-03', '2025-01-20');
    final gaveUp = read(2, ReadStatus.abandoned, '2025-06-01', '2025-06-09');
    final now = read(3, ReadStatus.reading, '2026-05-01', null);

    (String, String) labels(ReadingDates d) =>
        (d.startedLabel, d.finishedLabel);

    test('a book read once: plain labels', () {
      final d = loaded(Shelf.finished, started: oldStart, finished: oldFinish)
        ..reads = [first];
      expect(labels(d), ('Started', 'Finished'));
    });

    test('a reread going on: its number, and the read before it finished',
        () {
      final d = loaded(Shelf.currentlyReading,
          started: day, finished: oldFinish)
        ..reads = [now, first];
      expect(labels(d), ('Read 2 started', 'Read 1 finished'));
    });

    test('the finish is the last finished read, past a read given up', () {
      final d = loaded(Shelf.currentlyReading,
          started: day, finished: oldFinish)
        ..reads = [first, gaveUp, now];
      expect(labels(d), ('Read 3 started', 'Read 1 finished'));
    });

    test('Finished moved to Reading: the read it begins', () {
      final d = loaded(Shelf.finished, started: oldStart, finished: oldFinish)
        ..reads = [first]
        ..selectShelf(Shelf.currentlyReading, day);
      expect(labels(d), ('Read 2 started', 'Read 1 finished'));
    });

    test('Unfinished moved to Reading: the read given up "ended"', () {
      final d = loaded(Shelf.unfinished, finished: oldFinish)
        ..reads = [first, gaveUp]
        ..selectShelf(Shelf.currentlyReading, day);
      expect(labels(d), ('Read 3 started', 'Read 2 ended'));
    });

    test('a reread moved to Finished: one read again, plain labels', () {
      final d = loaded(Shelf.currentlyReading,
          started: day, finished: oldFinish)
        ..reads = [first, now]
        ..selectShelf(Shelf.finished, day);
      expect(labels(d), ('Started', 'Finished'));
    });

    test('a first read on Reading: plain labels', () {
      final d = loaded(Shelf.currentlyReading, started: day)
        ..reads = [read(1, ReadStatus.reading, '2026-05-01', null)];
      expect(labels(d), ('Started', 'Finished'));
    });

    test('loading another book forgets the reads', () {
      final d = loaded(Shelf.currentlyReading,
          started: day, finished: oldFinish)
        ..reads = [first, now]
        ..load(day, null, shelfId: Shelf.currentlyReading);
      expect(labels(d), ('Started', 'Finished'));
    });
  });
}
