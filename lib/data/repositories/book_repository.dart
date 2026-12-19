import 'dart:io';

import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/models/deleted_book.dart';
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

  /// Adds [books] with the reads their rows describe; a restore passes
  /// false for [deriveReads] and adds the reads itself. Returns their ids, in
  /// order (0 for one not inserted).
  Future<List<int>> addBooksBatch(List<Book> books, {bool deriveReads = true}) =>
      _databaseHelper.addBooksBatch(books, deriveReads: deriveReads);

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

  /// Sets just the given columns of book [id].
  Future<void> updateDetails(int id, Map<String, Object?> fields) =>
      _databaseHelper.updateBookDetails(id, fields);

  /// Moves the books to Recently Deleted, with their sessions, reads, tags,
  /// planner entries and covers.
  Future<void> deleteBooks(List<int> ids, {DateTime? deletedAt}) async {
    await _databaseHelper.moveBooksToDeleted(ids, deletedAt ?? DateTime.now());
    for (final id in ids) {
      await CoverService.setAside(id);
    }
  }

  /// What can still be recovered, newest first. Clears out the expired.
  Future<List<DeletedBook>> getDeletedBooks() async {
    await purgeDeletedBooks();
    return [
      for (final row in await _databaseHelper.getDeletedBooks())
        await _deletedBook(row),
    ];
  }

  Future<DeletedBook> _deletedBook(Map<String, Object?> row) async {
    final id = row['id'] as int;
    final book = row['book'] as Map;
    return DeletedBook(
      id: id,
      title: book['title'] as String? ?? '',
      author: book['author'] as String? ?? '',
      deletedAt: DateTime.parse(row['deleted_at'] as String),
      coverShape: book['cover_shape'] as int? ?? 0,
      coverPath: await CoverService.setAsidePath(id),
    );
  }

  Future<bool> restoreDeletedBook(int id) async {
    // The cover first, so it is there when the screens reload.
    await CoverService.bringBack(id);
    try {
      return await _databaseHelper.restoreDeletedBook(id);
    } catch (_) {
      await CoverService.setAside(id);
      rethrow;
    }
  }

  /// Restores each of [ids] still held; returns how many came back.
  Future<int> restoreDeletedBooks(Iterable<int> ids) async {
    var restored = 0;
    for (final id in ids) {
      if (await restoreDeletedBook(id)) restored++;
    }
    return restored;
  }

  /// How many books Recently Deleted holds, the expired cleared out first.
  Future<int> deletedBookCount() async {
    await purgeDeletedBooks();
    return _databaseHelper.countDeletedBooks();
  }

  Future<void> deletePermanently(int id) async {
    await _databaseHelper.removeDeletedBook(id);
    await CoverService.deleteSetAside(id);
  }

  /// Empties Recently Deleted.
  Future<void> deleteAllPermanently() async {
    await _databaseHelper.removeAllDeletedBooks();
    await CoverService.keepSetAside(const {});
  }

  Future<void> purgeDeletedBooks() async {
    final cutoff = DateTime.now()
        .subtract(const Duration(days: DeletedBook.daysKept));
    final held = await _databaseHelper.purgeDeletedBooks(cutoff);
    await CoverService.keepSetAside(held);
  }

  Future<void> updateCoverPath(int bookId, String? path) async {
    await _databaseHelper.updateCoverPath(bookId, path);
  }

  /// A copy of the whole library as it stands, to put back with
  /// [rollBackLibrary] if replacing it fails partway.
  Future<File> snapshotLibrary() => _databaseHelper.snapshot();

  Future<void> rollBackLibrary(File snapshot) =>
      _databaseHelper.rollBack(snapshot);

  /// Changes as anything in the library is written: the same before and
  /// after reading it table by table means the reads saw one moment.
  Future<int> changeCount() => _databaseHelper.totalChanges();

  /// Puts back the library a replacement the app closed during had begun to
  /// change. Before the database is first opened; returns whether there was
  /// one.
  static Future<bool> rollBackUnfinishedReplace() =>
      DatabaseHelper.rollBackUnfinished();

  /// Every book row (and with them their sessions, reads, tags and planner
  /// entries), keeping the cover files — for a restore, which has just
  /// unpacked the backup's covers.
  Future<int> deleteAllBookRows() => _databaseHelper.deleteAllBooks();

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

  /// Moves a book to [shelfId] (null leaves it where it is) with just the
  /// reading dates named in [dates] (`date_started` and/or `date_finished`,
  /// ISO strings or null to clear), through its reads, in one write. What a
  /// shelf move does to the dates on screen is `ReadingDates`' to decide;
  /// what it does to the reads is `ReadMoves.move`'s. Returns the book row as
  /// it now is.
  ///
  /// Keys left out are untouched, so a caller holding a stale copy of the book
  /// can't overwrite a date it never showed the reader.
  Future<Map<String, dynamic>?> moveToShelf(
    int bookId, {
    int? shelfId,
    Map<String, String?> dates = const {},
    DateTime? day,
  }) =>
      _databaseHelper.moveBookToShelf(bookId,
          shelfId: shelfId, dates: dates, day: day);

  /// Every book's id, title, author and ISBN, for checking an import
  /// against the library in one query.
  Future<List<Map<String, dynamic>>> getBookIdentities() =>
      _databaseHelper.getBookIdentities();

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