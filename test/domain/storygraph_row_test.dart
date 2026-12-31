import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/storygraph_row.dart';

void main() {
  StoryGraphRow parse(Map<String, String> cells) => StoryGraphRow.parse({
    'Title': 'Dune ',
    'Authors': 'Frank Herbert',
    ...cells,
  }, today: DateTime(2026, 12, 30))!;

  test('a finished audiobook', () {
    final row = parse({
      'Contributors': 'Mark Deakins (Narrator), Mark Deakins (Narrator)',
      'ISBN/UID': '9781705238783',
      'Format': 'audio',
      'Read Status': 'read',
      'Date Added': '2026/12/10',
      'Last Date Read': '2026/12/15',
      'Dates Read': '2026/12/15',
      'Read Count': '1',
      'Star Rating': '4.25',
      'Tags': 'sci-fi, favorites',
      'Owned?': 'Yes',
    });
    expect(row.book.title, 'Dune');
    expect(row.book.bookTypeId, BookType.audiobook);
    expect(row.book.narrator, 'Mark Deakins');
    expect(row.book.shelfId, Shelf.finished);
    expect(row.book.dateStarted, '2026-12-15');
    expect(row.book.dateFinished, '2026-12-15');
    expect(row.book.rating, 4.25);
    expect(row.book.isFavorite, true);
    expect(row.tags, ['sci-fi', 'owned']);
    expect(row.readCount, 1);
  });

  test('an unread book with blank cells', () {
    final row = parse({'Read Status': 'to-read', 'ISBN/UID': 'abc-123'});
    expect(row.book.shelfId, Shelf.wantToRead);
    expect(row.book.rating, null);
    expect(row.book.isbn, null);
    expect(row.book.dateFinished, null);
    expect(row.book.dateAdded, '2026-12-30');
  });

  test('a start date from a range that ends on the last read', () {
    final row = parse({
      'Read Status': 'read',
      'Last Date Read': '2026/02/09',
      'Dates Read': '2025/01/01-2025/01/05, 2026/02/01-2026/02/09',
    });
    expect(row.book.dateStarted, '2026-02-01');
  });

  test('a review written in HTML', () {
    final row = parse({'Review': '<div>One &amp; two<br>three</div>'});
    expect(row.book.userReview, 'One & two\nthree');
  });
}
