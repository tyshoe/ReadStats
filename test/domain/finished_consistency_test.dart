import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/library_filter.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/domain/reading_activity.dart';
import 'package:read_stats/domain/reading_stats.dart';
import 'package:read_stats/domain/seasons.dart';
import 'package:read_stats/domain/year_wrapped.dart';

/// Every count of finished books — Profile's lifetime and this-year, seasons,
/// monthly recaps, Wrapped, the activity feed and Library's year filter —
/// agrees on which books were finished and when.
///
/// Years are this year and the two before it: [ReadingStats] and
/// [MonthlyRecap.availableMonths] read the clock themselves, so the fixture
/// follows it rather than the other way round. This year's finishes are on
/// New Year's Day, so they are in the past whenever this runs.
void main() {
  final y = DateTime.now().year;
  final wrappedNow = DateTime(y + 1, 1, 15);

  var nextId = 0;
  final books = <Map<String, dynamic>>[];
  final sessions = <Map<String, dynamic>>[];

  /// A book on [shelf], finished at [finished] (or not), with a session the
  /// day it was started and, if it has one, on its finish day.
  int book(int shelf, DateTime? finished, {DateTime? started}) {
    final id = ++nextId;
    final start = started ??
        finished?.subtract(const Duration(days: 10)) ??
        DateTime(y - 1, 6, 1, 20);
    books.add({
      'id': id,
      'title': 'Book $id',
      'author': 'Author ${id % 4}',
      'book_type_id': BookType.paperback,
      'page_count': 200,
      'rating': 4.0,
      'is_favorite': 0,
      'shelf_id': shelf,
      'date_added': start.subtract(const Duration(days: 30)).toIso8601String(),
      'date_started': start.toIso8601String(),
      'date_finished': finished?.toIso8601String(),
    });
    for (final at in [start, ?finished]) {
      sessions.add({
        'book_id': id,
        'date': at.toIso8601String(),
        'pages_read': 40,
        'duration_minutes': 45,
      });
    }
    return id;
  }

  // Counted, by when.
  final b1 = book(Shelf.finished, DateTime(y - 2, 5, 10, 20));
  // Either side of a month end, both in the winter that began in December.
  final b2 = book(Shelf.finished, DateTime(y - 1, 1, 31, 23, 30));
  final b3 = book(Shelf.currentlyReading, DateTime(y - 1, 2, 1, 0, 10)); // reread
  final b4 = book(Shelf.wantToRead, DateTime(y - 1, 2, 28, 22));
  // Not counted: given up on, with the day it was in the finish date — on
  // the first day of spring, so the season boundary is tested too.
  book(Shelf.unfinished, DateTime(y - 1, 3, 1, 9));
  // Counted for all time only: read before the app.
  books.add({
    'id': ++nextId,
    'title': 'Undated',
    'author': 'Author 0',
    'book_type_id': BookType.paperback,
    'shelf_id': Shelf.finished,
    'date_added': DateTime(y - 2, 1, 2).toIso8601String(),
  });
  // Either side of the autumn–winter boundary.
  final b7 = book(Shelf.finished, DateTime(y - 1, 11, 30, 21));
  final b8 = book(Shelf.finished, DateTime(y - 1, 12, 1, 8));
  // Not counted.
  book(Shelf.currentlyReading, null);
  book(Shelf.wantToRead, null);
  book(Shelf.unfinished, null);
  // This year: across a year end, in the winter that began last December.
  final b12 = book(Shelf.finished, DateTime(y, 1, 1, 0, 0, 30),
      started: DateTime(y - 1, 12, 20, 20));
  final b13 = book(Shelf.currentlyReading, DateTime(y, 1, 1, 0, 1),
      started: DateTime(y - 1, 12, 22, 20));
  book(Shelf.unfinished, DateTime(y, 1, 1, 0, 2),
      started: DateTime(y - 1, 12, 23, 20));

  final byYear = {
    y - 2: {b1},
    y - 1: {b2, b3, b4, b7, b8},
    y: {b12, b13},
  };
  const undatedCount = 1;
  final dated = byYear.values.expand((ids) => ids).toSet();

  final byMonth = <(int, int), int>{
    (y - 2, 5): 1,
    (y - 1, 1): 1,
    (y - 1, 2): 2,
    (y - 1, 11): 1,
    (y - 1, 12): 1,
    (y, 1): 2,
  };

  final bySeason = <Season, int>{
    Season.of(DateTime(y - 2, 5)): 1,
    Season.of(DateTime(y - 1, 1)): 3,
    Season.of(DateTime(y - 1, 11)): 1,
    Season.of(DateTime(y - 1, 12)): 3,
  };

  test('ReadingStats: lifetime and this year', () {
    final stats = ReadingStats.from(books: books, sessions: sessions);
    expect(stats.booksFinished, dated.length + undatedCount);
    expect(stats.booksThisYear, byYear[y]!.length);
  });

  test('seasonStats, for every season with reading', () {
    final seasons = seasonsWithReading(books, sessions, wrappedNow);
    for (final season in bySeason.keys) {
      expect(seasons, contains(season), reason: season.id);
    }
    // Spring of last year has only the abandoned book in it.
    expect(seasons, contains(Season.of(DateTime(y - 1, 3, 1))));
    var total = 0;
    for (final season in seasons) {
      final count = seasonStats(season, books, sessions).booksFinished;
      expect(count, bySeason[season] ?? 0, reason: season.id);
      total += count;
    }
    expect(total, dated.length);
  });

  test('MonthlyRecap, every month', () {
    for (var year = y - 2; year <= y; year++) {
      for (var month = 1; month <= 12; month++) {
        final recap = MonthlyRecap.forMonth(
            books: books, sessions: sessions, year: year, month: month);
        expect(recap.booksFinishedCount, byMonth[(year, month)] ?? 0,
            reason: '$year-$month');
      }
    }
    final months =
        MonthlyRecap.availableMonths(books: books, sessions: sessions);
    for (final (year, month) in byMonth.keys) {
      expect(months, contains(DateTime(year, month)), reason: '$year-$month');
    }
  });

  test('YearWrapped, every year', () {
    final years = YearWrapped.availableYears(
        books: books, sessions: sessions, now: wrappedNow);
    for (final MapEntry(key: year, value: ids) in byYear.entries) {
      expect(years, contains(year));
      final wrapped = YearWrapped.forYear(
          books: books, sessions: sessions, year: year, now: wrappedNow);
      expect({for (final b in wrapped.finished) b.id}, ids, reason: '$year');
    }
  });

  test('activity feed: one finished entry per completed, dated read', () {
    final entries = ReadingActivity.build(books: books, sessions: sessions)
        .where((e) => e.kind == ActivityKind.finished);
    final byEntryYear = <int, Set<int>>{};
    for (final e in entries) {
      byEntryYear.putIfAbsent(e.date.year, () => {}).add(e.book!['id'] as int);
    }
    expect(byEntryYear, byYear);
    expect(entries.length, dated.length);
  });

  test("Library's finished-year filter", () {
    expect(LibraryFilter.finishedYearsOf(books),
        ['$y', '${y - 1}', '${y - 2}']);
    for (final MapEntry(key: year, value: ids) in byYear.entries) {
      final filter = LibraryFilter(
        bookTypes: const [],
        favoritesOnly: false,
        reviewedOnly: false,
        shelfId: null,
        seriesOnly: false,
        coverFilter: 'all',
        finishedYears: ['$year'],
        tags: const [],
        tagMode: 'any',
      );
      expect({for (final b in filter.apply(books, const {})) b['id']}, ids,
          reason: '$year');
    }
  });
}
