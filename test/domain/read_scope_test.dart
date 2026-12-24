import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/domain/read_history.dart';

/// Which read a session belongs with, for the progress the session pages and
/// the book page show: the read it falls in, or — after the last read ended,
/// with none going on — a new one, whose pages start from nothing.
void main() {
  Read read(int id, int status, String? start, String? end) => Read(
        id: id,
        bookId: 1,
        status: status,
        startedAt: start,
        finishedAt: end,
        createdAt: '2026-01-01T00:00:00.000',
      );

  final first = read(1, ReadStatus.finished, '2026-03-01', '2026-03-20T21:00');
  final again = read(2, ReadStatus.reading, '2026-06-01', null);
  final gaveUp = read(3, ReadStatus.abandoned, '2026-03-01', '2026-03-10');
  final undated = read(4, ReadStatus.finished, null, null);

  test('a session after the last read ended starts a new one', () {
    expect(ReadHistory.startsNewRead([first], '2026-03-21T08:00'), isTrue);
    expect(ReadHistory.startsNewRead([gaveUp], '2026-07-01'), isTrue);
  });

  test('not on the day it ended, nor within it', () {
    expect(ReadHistory.startsNewRead([first], '2026-03-20T23:00'), isFalse);
    expect(ReadHistory.startsNewRead([first], '2026-03-05'), isFalse);
  });

  test('not while a read is going on', () {
    expect(ReadHistory.startsNewRead([first, again], '2026-07-01'), isFalse);
    expect(ReadHistory.forSession([first, again], '2026-07-01'), again);
    // An old session still goes with the read it falls in.
    expect(ReadHistory.forSession([first, again], '2026-03-05'), first);
  });

  test('not after a read with no end date, nor for a book with none', () {
    expect(ReadHistory.startsNewRead([undated], '2026-07-01'), isFalse);
    expect(ReadHistory.startsNewRead(const [], '2026-07-01'), isFalse);
    expect(ReadHistory.startsNewRead([first], null), isFalse);
  });
}
