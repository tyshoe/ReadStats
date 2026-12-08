import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/services/cover_service.dart';

class BookRepository {
  final DatabaseHelper _databaseHelper;

  BookRepository([DatabaseHelper? db]) : _databaseHelper = db ?? DatabaseHelper();

  Future<int> addBook(Book book) async {
    return await _databaseHelper.insertBook(book.toMap());
  }

  /// Inserts a book from a raw row, as the book form builds it.
  Future<int> addBookRow(Map<String, dynamic> book) =>
      _databaseHelper.insertBook(book);

  /// Books as raw rows, with the joined shelf and series names the screens
  /// read. [getBooks] is the same list as models.
  Future<List<Map<String, dynamic>>> getBookRows(
          {int yearFilter = 0, int? shelfId}) =>
      _databaseHelper.getBooks(yearFilter: yearFilter, shelfId: shelfId);

  Future<void> addBooksBatch(List<Book> books) async {
    await _databaseHelper.addBooksBatch(books);
  }

  Future<List<Book>> getBooks({int yearFilter = 0, int? shelfId}) async {
    final booksMap = await _databaseHelper.getBooks(
      yearFilter: yearFilter,
      shelfId: shelfId,
    );
    return booksMap.map((map) => Book.fromMap(map)).toList();
  }

  Future<int> updateBook(Book book) async {
    return await _databaseHelper.updateBook(book.toMap());
  }

  /// The year each book first came out, by book id, in one write.
  Future<void> setFirstPublished(Map<int, int> yearsById) =>
      _databaseHelper.updateFirstPublished(yearsById);

  Future<int> deleteBook(int id) async {
    await CoverService.delete(id);
    return await _databaseHelper.deleteBook(id);
  }

  Future<void> deleteBooksBatch(List<int> ids) async {
    for (final id in ids) {
      await CoverService.delete(id);
    }
    await _databaseHelper.deleteBooksBatch(ids);
  }

  Future<void> updateCoverPath(int bookId, String? path) async {
    await _databaseHelper.updateCoverPath(bookId, path);
  }

  Future<int> deleteAllBooks() async {
    await CoverService.deleteAllCovers();
    return await _databaseHelper.deleteAllBooks();
  }

  Future<Map<String, dynamic>?> getBookById(int bookId) async {
    return await _databaseHelper.getBookById(bookId);
  }

  Future<Map<String, dynamic>> getBookStats(int bookId) async {
    return await _databaseHelper.getBookStats(bookId);
  }

  Future<Map<String, dynamic>> getAllBookStats(int yearFilter) async {
    return await _databaseHelper.getAllBookStats(yearFilter);
  }

  Future<Map<double, int>> getRatingDistribution({int selectedYear = 0}) {
    return _databaseHelper.getRatingDistribution(selectedYear: selectedYear);
  }

  Future<List<int>> getBookYears() async {
    return await _databaseHelper.getBookYears();
  }

  /// Null is "not rated", which is not the same as 0 stars.
  Future<void> setRating(int bookId, double? rating) =>
      _databaseHelper.updateBookRating(bookId, rating);

  /// A blank review is stored as none.
  Future<void> setReview(int bookId, String? review) {
    final text = review?.trim();
    return _databaseHelper.updateBookReview(
        bookId, text == null || text.isEmpty ? null : text);
  }

  /// Writes just the reading dates named in [dates] (`date_started` and/or
  /// `date_finished`, ISO strings or null to clear).
  ///
  /// Keys left out are untouched, so a caller holding a stale copy of the book
  /// can't overwrite a date it never showed the reader.
  Future<void> updateReadingDates(
    int bookId,
    Map<String, String?> dates,
  ) async {
    if (dates.isEmpty) return;
    await _databaseHelper.updateBookPartial(bookId, dates);
  }

  Future<bool> doesBookExist(String title, String author, {int? excludeId}) async {
    final books = await _databaseHelper.getBooksByTitleAndAuthor(title, author);
    if (excludeId != null) {
      return books.any((book) => book['id'] != excludeId);
    }
    return books.isNotEmpty;
  }

  Future<List<String>> getAuthorSuggestions(String query) async {
    return await _databaseHelper.getAuthorSuggestions(query);
  }

  Future<List<String>> getNarratorSuggestions(String query) =>
      _databaseHelper.getNarratorSuggestions(query);

  Future<void> toggleFavoriteStatus(int bookId, bool isFavorite) async {
    await _databaseHelper.updateBookFavoriteStatus(bookId, isFavorite ? 1 : 0);
  }

  Future<void> updateBookShelf(int bookId, int shelfId) async {
    await _databaseHelper.updateBookShelf(bookId, shelfId);
  }

  Future<List<Map<String, dynamic>>> getBookCountsPerType() async {
    return await _databaseHelper.getBookCountsPerType();
  }

  // --- Shelf passthrough ---

  Future<List<Map<String, dynamic>>> getShelves() async {
    return await _databaseHelper.getShelves();
  }

  Future<int> insertShelf(Map<String, dynamic> shelf) async {
    return await _databaseHelper.insertShelf(shelf);
  }

  Future<int> updateShelf(Map<String, dynamic> shelf) async {
    return await _databaseHelper.updateShelf(shelf);
  }

  Future<void> deleteShelf(int shelfId) async {
    await _databaseHelper.deleteShelf(shelfId);
  }

  Future<void> updateShelfSortOrders(List<Map<String, dynamic>> shelves) async {
    await _databaseHelper.updateShelfSortOrders(shelves);
  }
}