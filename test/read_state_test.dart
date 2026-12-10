import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/models/read_state.dart';
import 'package:read_stats/data/models/shelf.dart';

/// The rule every count of finished books shares. A row that carries its
/// finished reads counts each of them; one without falls back to the row: a
/// read was completed when the book is on Finished, or carries a finish date
/// on any shelf but Unfinished, and the finish date, when there is one, is
/// when.
void main() {
  const started = '2025-03-01T20:00:00.000';
  const finished = '2025-03-09T21:30:00.000';
  final finishedAt = DateTime.parse(finished);

  Map<String, dynamic> row(Object? shelf, {String? start, String? finish}) => {
        'shelf_id': shelf,
        'date_started': start,
        'date_finished': finish,
      };

  // shelf → (completed with no finish date, completed with one)
  const expected = {
    Shelf.currentlyReading: (false, true),
    Shelf.wantToRead: (false, true),
    Shelf.finished: (true, true),
    Shelf.unfinished: (false, false),
  };

  for (final MapEntry(key: shelf, value: (undated, dated)) in expected.entries) {
    group('shelf $shelf', () {
      for (final (name, start, finish) in [
        ('no dates', null, null),
        ('start only', started, null),
        ('finish only', null, finished),
        ('both', started, finished),
      ]) {
        test(name, () {
          final hasFinish = finish != null;
          final completed = hasFinish ? dated : undated;
          for (final id in [shelf, '$shelf']) {
            final book = row(id, start: start, finish: finish);
            expect(ReadState.isCompleted(book), completed, reason: 'id $id');
            expect(
              ReadState.completedAt(book),
              completed && hasFinish ? finishedAt : null,
              reason: 'id $id',
            );
          }

          final model = Book(
            title: 't',
            author: 'a',
            rating: null,
            isFavorite: false,
            bookTypeId: 1,
            dateAdded: started,
            dateStarted: start,
            dateFinished: finish,
            shelfId: shelf,
          );
          final completions = ReadState.bookCompletions(model);
          expect(completions.isNotEmpty, completed);
          expect(completions.lastOrNull?.finishedAt,
              completed && hasFinish ? finishedAt : null);
        });
      }
    });
  }

  test('an undated Finished book is completed, with no date', () {
    final book = row(Shelf.finished);
    expect(ReadState.isCompleted(book), isTrue);
    expect(ReadState.completedAt(book), isNull);
  });

  test('an empty finish date is no finish date', () {
    expect(ReadState.isCompleted(row(Shelf.currentlyReading, finish: '')),
        isFalse);
    expect(ReadState.completedAt(row(Shelf.finished, finish: '')), isNull);
  });

  test('an unreadable finish date is no finish date', () {
    expect(ReadState.isCompleted(row(Shelf.wantToRead, finish: 'soon')),
        isFalse);
    expect(ReadState.isCompleted(row(Shelf.finished, finish: 'soon')), isTrue);
    expect(ReadState.completedAt(row(Shelf.finished, finish: 'soon')), isNull);
  });

  test('a missing or unknown shelf goes by the finish date alone', () {
    expect(ReadState.isCompleted(row(null)), isFalse);
    expect(ReadState.completedAt(row(null, finish: finished)), finishedAt);
    expect(ReadState.completedAt(row('x', finish: finished)), finishedAt);
  });

  test('a start after the finish still counts on the finish date', () {
    final book =
        row(Shelf.finished, start: '2025-04-01T00:00:00.000', finish: finished);
    expect(ReadState.completedAt(book), finishedAt);
  });

  group('a row with its finished reads', () {
    // As the books query lists them: id|started|finished|rating, unordered.
    Map<String, dynamic> withReads(String? reads, {Object? shelf}) => {
          ...row(shelf ?? Shelf.currentlyReading,
              start: '2026-12-01T00:00:00.000', finish: finished),
          ReadState.column: reads,
        };

    test('each read counts, earliest first, undated ones before', () {
      final book = withReads(
          '9|2026-01-02T00:00:00.000|2026-02-01T21:00:00.000|5.0;'
          '4|2024-06-01T00:00:00.000|2024-06-09T00:00:00.000|;'
          '7|||3.5');
      final c = ReadState.completions(book);
      expect([for (final x in c) x.readId], [7, 4, 9]);
      expect(c[0].finishedAt, isNull);
      expect(c[0].rating, 3.5);
      expect(c[1].rating, isNull);
      expect(c[2].startedAt, DateTime(2026, 1, 2));
      expect(ReadState.isCompleted(book), isTrue);
      expect(ReadState.completedDates(book),
          [DateTime(2024, 6, 9), DateTime(2026, 2, 1, 21)]);
      expect(ReadState.completedAt(book), DateTime(2026, 2, 1, 21));
      expect(ReadState.completedIn(book, 2024), isTrue);
      expect(ReadState.completedIn(book, 2025), isFalse);
    });

    test('no finished reads: not completed, whatever the row says', () {
      for (final reads in [null, '']) {
        final book = withReads(reads, shelf: Shelf.finished);
        expect(ReadState.isCompleted(book), isFalse);
        expect(ReadState.completedAt(book), isNull);
      }
    });

    test('the same for a Book', () {
      Book model(String? reads) => Book(
            title: 't',
            author: 'a',
            rating: null,
            isFavorite: false,
            bookTypeId: 1,
            dateAdded: started,
            dateFinished: finished,
            shelfId: Shelf.finished,
            finishedReads: reads,
          );
      expect(ReadState.bookCompletions(model('')), isEmpty);
      expect(
          ReadState.bookCompletions(model('1||2025-01-01T00:00:00.000|;'
                  '2||2026-01-01T00:00:00.000|'))
              .map((c) => c.finishedAt!.year),
          [2025, 2026]);
      expect(Book.fromMap({ReadState.column: null}).finishedReads, '');
      expect(Book.fromMap(const {}).finishedReads, isNull);
    });

    test('keeping some of them', () {
      final book = withReads(
          '1|2025-03-01T00:00:00.000|2025-03-09T00:00:00.000|4.0;'
          '2|2026-03-01T00:00:00.000|2026-03-09T00:00:00.000|5.0');
      final kept = ReadState.keeping(book, (c) => c.finishedAt!.year == 2026);
      final c = ReadState.completions(kept).single;
      expect((c.readId, c.rating, c.startedAt), (2, 5.0, DateTime(2026, 3)));
      expect(ReadState.completions(book), hasLength(2));
      expect(ReadState.completions(ReadState.keeping(book, (_) => false)),
          isEmpty);
      // A row without reads keeps what its row gives.
      final plain = ReadState.keeping(row(Shelf.finished, finish: finished),
          (_) => true);
      expect(ReadState.completedAt(plain), finishedAt);
    });
  });
}
