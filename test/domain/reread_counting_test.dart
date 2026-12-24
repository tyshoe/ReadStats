import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/read_state.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/library_filter.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/domain/reading_activity.dart';
import 'package:read_stats/domain/reading_stats.dart';
import 'package:read_stats/domain/seasons.dart';
import 'package:read_stats/domain/year_wrapped.dart';

/// Every completed read counts as a book finished, in the period it ended
/// in; a book finished twice in one month or year is listed once, ×2.
void main() {
  String read(int id, String start, String end, [double? rating]) =>
      '$id|$start|$end|${rating ?? ''}';

  /// A book as the books query gives it, with its finished reads.
  Map<String, dynamic> book(int id, List<String> reads,
          {int type = BookType.paperback,
          String? author,
          double? rating,
          int shelf = Shelf.finished}) =>
      {
        'id': id,
        'title': 'Book $id',
        'author': author ?? 'Author $id',
        'book_type_id': type,
        'page_count': 200,
        'shelf_id': shelf,
        'rating': rating,
        'date_added': '2024-01-01T00:00:00.000',
        ReadState.column: reads.join(';'),
      };

  // Read in March 2025, then again in January and June 2026 — and Book 2,
  // read once in June 2026. Book 3 twice in the same week of June 2026.
  final twice = book(1, [
    read(1, '2025-03-01T20:00:00.000', '2025-03-10T21:00:00.000', 3.0),
    read(2, '2026-01-02T20:00:00.000', '2026-01-09T21:00:00.000', 4.0),
    read(3, '2026-06-01T20:00:00.000', '2026-06-05T21:00:00.000', 5.0),
  ], rating: 5.0, type: BookType.ebook);
  final once = book(2, [
    read(4, '2026-06-02T20:00:00.000', '2026-06-20T21:00:00.000', 4.5),
  ], author: 'Author 1');
  final sameMonth = book(3, [
    read(5, '2026-06-07T20:00:00.000', '2026-06-08T21:00:00.000', 4.0),
    read(6, '2026-06-12T20:00:00.000', '2026-06-13T21:00:00.000', 4.5),
  ], rating: 4.5);
  final reading = book(4, [], shelf: Shelf.currentlyReading);
  final books = [twice, once, sameMonth, reading];

  test('ReadingStats counts every read', () {
    final s = ReadingStats.from(books: books, sessions: const []);
    expect(s.booksFinished, 6);
    expect(s.ebooksFinished, 3);
    expect(s.physicalFinished, 3);
  });

  test('seasons count the reads that ended in them', () {
    final spring = Season.of(DateTime(2025, 3, 10));
    final summer = Season.of(DateTime(2026, 6, 5));
    final winter = Season.of(DateTime(2026, 1, 9));
    expect(seasonStats(spring, books, const []).booksFinished, 1);
    expect(seasonStats(summer, books, const []).booksFinished, 4);
    expect(seasonStats(winter, books, const []).booksFinished, 1);
    expect(
        seasonsWithReading(books, const [], DateTime(2026, 7))
            .map((s) => s.start),
        containsAll([spring.start, winter.start, summer.start]));
  });

  test("Wrapped lists a book once, ×2, with its year's last read", () {
    final w = YearWrapped.forYear(
        books: books,
        sessions: const [],
        year: 2026,
        now: DateTime(2026, 12, 9));
    expect(w.booksFinished, 5);
    expect(w.finished, hasLength(3));
    final b1 = w.finished.firstWhere((b) => b.id == 1);
    expect(b1.timesFinished, 2);
    expect(b1.rating, 5.0);
    expect(b1.finishedAt, DateTime(2026, 6, 5, 21));
    expect(b1.startedAt, DateTime(2026, 6, 1, 20));
    expect(w.booksByMonth[0], 1); // January's read of book 1
    expect(w.booksByMonth[5], 4);
    expect(w.formatCounts[WrappedFormat.ebook], 2);
    expect(w.finishedBookPages, 1000);
    // Author 1 had been finished before 2026, so they aren't new.
    expect(w.newAuthors, 1);

    final earlier = YearWrapped.forYear(
        books: books,
        sessions: const [],
        year: 2025,
        now: DateTime(2026, 12, 9));
    expect(earlier.booksFinished, 1);
    expect(earlier.finished.single.rating, 3.0);
    expect(earlier.finished.single.timesFinished, 1);
    expect(YearWrapped.availableYears(
            books: books, sessions: const [], now: DateTime(2026, 12, 9)),
        [2026, 2025]);
  });

  test('the recap lists a book once, ×2, and counts both', () {
    final r = MonthlyRecap.forMonth(
        books: books, sessions: const [], year: 2026, month: 6);
    expect(r.booksFinishedCount, 4);
    expect(r.booksFinished, hasLength(3));
    final b3 = r.booksFinished.firstWhere((b) => b.id == 3);
    expect((b3.timesFinished, b3.rating), (2, 4.5));
    // On its last finish day only.
    expect(r.calendar[13]!.finished.map((b) => b.id), [3]);
    expect(r.calendar[8], isNull);
    final july = MonthlyRecap.forMonth(
        books: books, sessions: const [], year: 2026, month: 7);
    expect(july.previousBooksFinished, 4);
    expect(
        MonthlyRecap.availableMonths(books: books, sessions: const [])
            .where((m) => m.year < 2026 || m.month <= 6),
        containsAll([DateTime(2025, 3), DateTime(2026, 1), DateTime(2026, 6)]));
  });

  test("the Library's years are every year a book was finished in", () {
    expect(LibraryFilter.finishedYearsOf(books), ['2026', '2025']);
  });

  test('the activity feed has a finish for each read', () {
    final finishes = ReadingActivity.build(books: books, sessions: const [])
        .where((e) => e.kind == ActivityKind.finished)
        .toList();
    expect(finishes, hasLength(6));
    expect(finishes.where((e) => e.book?['id'] == 1), hasLength(3));
  });
}
