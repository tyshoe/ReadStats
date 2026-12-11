part of 'database_helper.dart';

/// Books: reads, writes and the lookups the book form uses.
extension BookQueries on DatabaseHelper {
  /// Inserts [books], each with the reads its row describes — unless
  /// [deriveReads] is false, for a restore that adds sessions and reads after
  /// and calls [ReadQueries.deriveMissingReads] itself. Returns each book's
  /// id, in order, or 0 for one that wasn't inserted.
  Future<List<int>> addBooksBatch(List<Book> books,
      {bool deriveReads = true}) async {
    final db = await database;
    final ids = await db.transaction((txn) async {
      final batch = txn.batch();
      for (var book in books) {
        batch.insert(
          'books',
          book.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore, // Avoid duplicate ID errors
        );
      }
      final results = await batch.commit();
      if (deriveReads) await _deriveMissingReads(txn, moveShelves: false);
      return [for (final r in results) r is int && r > 0 ? r : 0];
    });
    DatabaseHelper.booksChanged.notify();
    if (kDebugMode) {
      print('Batch book insert complete. ${books.length} books added.');
    }
    return ids;
  }

  Future<List<int>> getBookYears() async {
    final db = await database;
    try {
      final result = await db.rawQuery('''
      SELECT DISTINCT strftime('%Y', r.finished_at) AS year
      FROM reads r
      WHERE ${ReadState.datedFinishSql()}
      ORDER BY year DESC
    ''');

      // Convert the result to List<int> to return valid years
      return result.map((row) {
        return int.tryParse(row['year'].toString()) ?? 0;
      }).toList();
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching valid book years: $e');
      }
      return [];
    }
  }

  Future<Map<String, dynamic>?> getBookById(int bookId) async {
    final db = await database;
    final result = await db.rawQuery('''
      SELECT b.*, s.name as shelf_name, se.name as series_name,
        ${ReadState.finishedReadsSql()},
        ${ReadState.readsListSql()}
      FROM books b
      LEFT JOIN shelves s ON b.shelf_id = s.id
      LEFT JOIN series se ON b.series_id = se.id
      WHERE b.id = ?
    ''', [bookId]);

    if (result.isNotEmpty) {
      return result.first;
    }
    return null;
  }

  /// Inserts a book with the reads its row describes, on the shelf it was
  /// given.
  Future<int> insertBook(Map<String, dynamic> book) async {
    final db = await database;
    final id = await db.transaction((txn) async {
      final id = await txn.insert('books', book);
      final state = await _readState(txn, id);
      if (state != null) {
        final plan =
            ReadsFromBookRow.derive(state.book, const [], now: DateTime.now());
        if (plan.reads.isNotEmpty) {
          await _applyReadPlan(txn, state, ReadPlan(reads: plan.reads));
        }
      }
      return id;
    });
    DatabaseHelper.booksChanged.notify();
    return id;
  }

  Future<List<Map<String, dynamic>>> getBooks({int yearFilter = 0, int? shelfId}) async {
    try {
      final db = await database;

      final List<String> conditions = [];
      final List<dynamic> arguments = [];

      // A year's books are those with a read completed in it.
      if (yearFilter != 0) {
        conditions.add('EXISTS (SELECT 1 FROM reads r '
            'WHERE r.book_id = b.id AND ${ReadState.datedFinishSql()} '
            "AND strftime('%Y', r.finished_at) = ?)");
        arguments.add(yearFilter.toString());
      }

      if (shelfId != null) {
        conditions.add('b.shelf_id = ?');
        arguments.add(shelfId);
      }

      String query = '''
        SELECT b.*, s.name as shelf_name, se.name as series_name,
          ${ReadState.finishedReadsSql()},
          ${ReadState.readsListSql()}
        FROM books b
        LEFT JOIN shelves s ON b.shelf_id = s.id
        LEFT JOIN series se ON b.series_id = se.id
      ''';

      if (conditions.isNotEmpty) {
        query += ' WHERE ${conditions.join(' AND ')}';
      }
      query += ' ORDER BY b.date_finished DESC';

      final result = await db.rawQuery(query, arguments);
      return result;
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching books: $e');
      }
      return [];
    }
  }

  /// Saves a whole book row, as the book form and importers build it. Its
  /// shelf, dates, rating and review go through its reads
  /// ([ReadMoves.formEdit]) — only what differs from the stored book — and
  /// everything else is written as it is.
  Future<int> updateBook(Map<String, dynamic> book) async {
    final db = await database;
    final id = book['id'] as int;
    final result = await db.transaction((txn) async {
      final plain = {...book}
        ..remove('shelf_id')
        ..removeWhere((k, _) => BookMirror.columns.contains(k));
      final result = await txn.update('books', plain,
          where: 'id = ?', whereArgs: [id]);
      final state = await _readState(txn, id);
      if (state != null) {
        final rating = book['rating'];
        await _applyReadPlan(
          txn,
          state,
          ReadMoves.formEdit(
            state,
            shelfId: book['shelf_id'] as int?,
            started: book['date_started'] as String?,
            finished: book['date_finished'] as String?,
            rating: rating is num ? rating.toDouble() : null,
            review: book['user_review'] as String?,
            day: DateTime.now(),
            now: DateTime.now(),
          ),
        );
      }
      return result;
    });
    DatabaseHelper.booksChanged.notify();
    DatabaseHelper.sessionsChanged.notify();
    return result;
  }

  /// Sets the year several books first came out, by book id, with one
  /// change notice for them all.
  Future<void> updateFirstPublished(Map<int, int> yearsById) async {
    if (yearsById.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final e in yearsById.entries) {
      batch.update('books', {'first_published': e.value},
          where: 'id = ?', whereArgs: [e.key]);
    }
    await batch.commit(noResult: true);
    DatabaseHelper.booksChanged.notify();
  }

  /// Sets only the given columns of one book — for details taken from Open
  /// Library on the book page, which never touch its reads.
  Future<void> updateBookDetails(int id, Map<String, Object?> fields) async {
    if (fields.isEmpty) return;
    final db = await database;
    await db.update('books', fields, where: 'id = ?', whereArgs: [id]);
    DatabaseHelper.booksChanged.notify();
  }

  Future<int> deleteBook(int id) async {
    final db = await database;
    final result = await db.delete(
      'books',
      where: 'id = ?',
      whereArgs: [id],
    );
    DatabaseHelper.booksChanged.notify();
    return result;
  }

  Future<void> updateCoverPath(int bookId, String? path) async {
    final db = await database;
    await db.update(
      'books',
      {'cover_path': path},
      where: 'id = ?',
      whereArgs: [bookId],
    );
    DatabaseHelper.booksChanged.notify();
  }

  Future<void> deleteBooksBatch(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await database;
    final placeholders = ids.map((_) => '?').join(', ');
    await db.rawDelete(
      'DELETE FROM books WHERE id IN ($placeholders)',
      ids,
    );
    DatabaseHelper.booksChanged.notify();
  }

  Future<int> deleteAllBooks() async {
    final db = await database;
    final result = await db.delete('books');
    // Series exist only through their books.
    await db.delete('series_placeholders');
    await db.delete('series');
    DatabaseHelper.booksChanged.notify();
    return result;
  }

  Future<List<Map<String, dynamic>>> getBooksByTitleAndAuthor(String title, String author) async {
    final db = await database;
    return await db.query(
      'books',
      where: 'title = ? AND author = ?',
      whereArgs: [title, author],
    );
  }

  // Add to DatabaseHelper class
  Future<List<String>> getAuthorSuggestions(String query) async {
    final db = await database;
    final result = await db.rawQuery('''
    SELECT DISTINCT author FROM books 
    WHERE author LIKE ? 
    ORDER BY 
      CASE WHEN author LIKE ? THEN 0 ELSE 1 END,  -- Exact matches first
      author COLLATE NOCASE ASC
    LIMIT 5  -- Limit suggestions for performance
  ''', ['%$query%', '$query%']);
    return result.map((row) => row['author'] as String).toList();
  }

  /// Narrators on the reader's books whose name contains [query], names
  /// starting with it first. The column can hold a comma-separated cast, so
  /// each name is offered on its own.
  Future<List<String>> getNarratorSuggestions(String query) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT DISTINCT narrator FROM books WHERE narrator LIKE ?',
      ['%$query%'],
    );
    final q = query.toLowerCase();
    final names = <String>{
      for (final row in rows)
        for (final name in (row['narrator'] as String).split(','))
          if (name.trim().toLowerCase().contains(q)) name.trim(),
    }.toList();
    int rank(String n) => n.toLowerCase().startsWith(q) ? 0 : 1;
    names.sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      return byRank != 0
          ? byRank
          : a.toLowerCase().compareTo(b.toLowerCase());
    });
    return names.take(5).toList();
  }

  Future<void> updateBookFavoriteStatus(int bookId, int isFavorite) async {
    final db = await database;
    await db.update(
      'books',
      {'is_favorite': isFavorite},
      where: 'id = ?',
      whereArgs: [bookId],
    );
    DatabaseHelper.booksChanged.notify();
  }

  /// The reader's rating: null when not rated, which is not the same as 0.
  /// It goes on the read it belongs to ([ReadHistory.rated]).
  Future<void> updateBookRating(int bookId, double? rating) => changeReads(
      bookId,
      (s) => ReadMoves.move(s,
          rating: rating, day: DateTime.now(), now: DateTime.now()));

  /// The reader's review; null clears it. On the same read as the rating.
  Future<void> updateBookReview(int bookId, String? review) => changeReads(
      bookId,
      (s) => ReadMoves.move(s,
          review: review, day: DateTime.now(), now: DateTime.now()));

  /// Moves a book to [shelfId] (null leaves the shelf) with the reading
  /// dates the page changed in [dates] (`date_started` / `date_finished`,
  /// ISO strings or null), on [day], through its reads ([ReadMoves.move]):
  /// one transaction, one change notice. Returns the book row as it now is.
  Future<Map<String, dynamic>?> moveBookToShelf(
    int bookId, {
    int? shelfId,
    Map<String, String?> dates = const {},
    DateTime? day,
  }) {
    assert(dates.keys.every({'date_started', 'date_finished'}.contains));
    return changeReads(
        bookId,
        (s) => ReadMoves.move(s,
            shelfId: shelfId,
            dates: dates,
            day: day ?? DateTime.now(),
            now: DateTime.now()));
  }
}
