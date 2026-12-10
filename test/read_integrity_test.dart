import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/read_history.dart';

/// Each invariant `ReadIntegrity` checks, holding and broken.
void main() {
  Read read(int id, int status, {String? start, String? end, double? rating}) =>
      Read(
        id: id,
        bookId: 1,
        status: status,
        startedAt: start,
        finishedAt: end,
        rating: rating,
        createdAt: '2026-01-01T00:00:00.000',
      );

  Map<String, dynamic> book(int shelf, List<Read> reads) => {
        'id': 1,
        'shelf_id': shelf,
        ...?BookMirror.of(reads),
      };

  final done = read(1, ReadStatus.finished,
      start: '2025-01-01', end: '2025-02-01', rating: 4);
  final reading = read(2, ReadStatus.reading, start: '2025-06-01');

  List<String> check(Map<String, dynamic> b, List<Read> reads,
          [List<({int id, int? readId})> sessions = const []]) =>
      ReadIntegrity.check(b, reads, sessions);

  test('a consistent reread in progress', () {
    final reads = [done, reading];
    expect(
        check(book(Shelf.currentlyReading, reads), reads, [
          (id: 1, readId: 1),
          (id: 2, readId: 2),
        ]),
        isEmpty);
  });

  test('two reading reads', () {
    final reads = [reading, read(3, ReadStatus.reading, start: '2025-07-01')];
    expect(check(book(Shelf.currentlyReading, reads), reads),
        contains(contains('2 reading reads')));
  });

  test('a session with no read, or a read of something else', () {
    final reads = [done];
    final problems = check(book(Shelf.finished, reads), reads, [
      (id: 1, readId: null),
      (id: 2, readId: 99),
    ]);
    expect(problems, [contains('session 1 has no read'), contains('session 2 points at read 99')]);
  });

  test('sessions with no read are fine on a book with no reads', () {
    expect(check({'id': 1, 'shelf_id': Shelf.wantToRead}, [], [(id: 1, readId: null)]),
        isEmpty);
  });

  test('the mirror out of step', () {
    final reads = [done];
    final b = {...book(Shelf.finished, reads), 'date_finished': '2024-01-01'};
    expect(check(b, reads), [contains('mirror is out of step')]);
    final rated = {...book(Shelf.finished, reads), 'rating': 2.0};
    expect(check(rated, reads), [contains('mirror is out of step')]);
  });

  test('a rating of 4 and of 4.0 are the same', () {
    final reads = [done];
    expect(check({...book(Shelf.finished, reads), 'rating': 4}, reads), isEmpty);
  });

  test('shelf against reads', () {
    expect(check(book(Shelf.currentlyReading, [done]), [done]),
        [contains('no read is going on')]);
    expect(check(book(Shelf.wantToRead, [reading]), [reading]),
        [contains('a read is going on')]);
    final abandoned = read(3, ReadStatus.abandoned, start: '2025-03-01');
    expect(check(book(Shelf.finished, [abandoned]), [abandoned]),
        [contains('on Finished')]);
    expect(check(book(Shelf.unfinished, [done]), [done]),
        [contains('on Unfinished')]);
    expect(check({'id': 1, 'shelf_id': Shelf.finished}, []),
        [contains('on Finished')]);
    // Want to reread: To Read with an ended read is fine.
    expect(check(book(Shelf.wantToRead, [done]), [done]), isEmpty);
  });
}
