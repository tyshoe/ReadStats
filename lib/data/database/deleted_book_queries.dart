part of 'database_helper.dart';

/// Recently Deleted. A deleted book leaves `books` altogether, so no other
/// query has to know about it: its row and everything that cascades with it
/// are kept as JSON in `deleted_books` until restored or purged.
extension DeletedBookQueries on DatabaseHelper {
  /// The tables holding a book's own rows, in the order they go back in:
  /// sessions point at reads.
  static const _bookTables = ['reads', 'sessions', 'planner_books'];

  Future<void> moveBooksToDeleted(List<int> ids, DateTime deletedAt) async {
    if (ids.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      for (final id in ids) {
        final books =
            await txn.query('books', where: 'id = ?', whereArgs: [id]);
        if (books.isEmpty) continue;
        final book = books.first;

        final series = book['series_id'] == null
            ? const <Map<String, Object?>>[]
            : await txn.query('series',
                where: 'id = ?', whereArgs: [book['series_id']]);
        // Tags by name, not id: one may be deleted before the book is back.
        final tags = await txn.rawQuery('''
          SELECT tags.name, tags.color FROM tags
          INNER JOIN book_tags ON tags.id = book_tags.tag_id
          WHERE book_tags.book_id = ?
        ''', [id]);

        final data = <String, Object?>{
          'book': book,
          'series': series.isEmpty ? null : series.first,
          'tags': tags,
          for (final table in _bookTables)
            table: await txn
                .query(table, where: 'book_id = ?', whereArgs: [id]),
        };
        await txn.insert(
          'deleted_books',
          {
            'id': id,
            'deleted_at': deletedAt.toIso8601String(),
            'data': jsonEncode(data),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await txn.delete('books', where: 'id = ?', whereArgs: [id]);
      }
    });
    _notifyBookMoved();
  }

  /// Puts a deleted book back as it was, under the same id. Does nothing if
  /// it has already been restored or purged.
  Future<bool> restoreDeletedBook(int id) async {
    final db = await database;
    final restored = await db.transaction((txn) async {
      final rows = await txn
          .query('deleted_books', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return false;
      final data =
          jsonDecode(rows.first['data'] as String) as Map<String, dynamic>;
      final book = Map<String, Object?>.from(data['book'] as Map);

      // Its series and shelf may have gone since.
      final series = data['series'] as Map<String, dynamic>?;
      if (series != null) {
        final found = await txn.query('series',
            where: 'name = ?', whereArgs: [series['name']]);
        book['series_id'] = found.isNotEmpty
            ? found.first['id']
            : await txn.insert('series', {
                'name': series['name'],
                'reading_order': series['reading_order'],
              });
      }
      final shelf = await txn
          .query('shelves', where: 'id = ?', whereArgs: [book['shelf_id']]);
      if (shelf.isEmpty) book['shelf_id'] = Shelf.wantToRead;
      await txn.insert('books', await _fitTo(txn, 'books', book));

      for (final table in _bookTables) {
        for (final row in data[table] as List) {
          final values = await _fitTo(txn, table, row as Map);
          if (table == 'planner_books') {
            // At the end of Up Next: its old place may belong to another.
            values.remove('id');
            final last = await txn.rawQuery(
                'SELECT MAX(sort_order) AS m FROM planner_books');
            values['sort_order'] = ((last.first['m'] as int?) ?? -1) + 1;
          }
          await txn.insert(table, values);
        }
      }

      for (final tag in (data['tags'] as List).cast<Map<String, dynamic>>()) {
        final found = await txn
            .query('tags', where: 'name = ?', whereArgs: [tag['name']]);
        final tagId = found.isNotEmpty
            ? found.first['id']
            : await txn.insert(
                'tags', {'name': tag['name'], 'color': tag['color']});
        await txn.insert('book_tags', {'book_id': id, 'tag_id': tagId});
      }

      await txn.delete('deleted_books', where: 'id = ?', whereArgs: [id]);
      return true;
    });
    if (restored) _notifyBookMoved();
    return restored;
  }

  /// [row] without the columns [table] no longer has, so a book deleted
  /// before an update that dropped or renamed one still comes back.
  /// Columns added since take their defaults.
  Future<Map<String, Object?>> _fitTo(
      Transaction txn, String table, Map row) async {
    final columns = {
      for (final c in await txn.rawQuery('PRAGMA table_info($table)'))
        c['name'] as String,
    };
    return {
      for (final MapEntry(:key, :value) in row.entries)
        if (columns.contains(key)) key as String: value as Object?,
    };
  }

  Future<int> countDeletedBooks() async {
    final db = await database;
    return Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM deleted_books')) ??
        0;
  }

  /// Newest first: `id`, `deleted_at` and the book's row as `book`.
  Future<List<Map<String, Object?>>> getDeletedBooks() async {
    final db = await database;
    final rows = await db.query('deleted_books', orderBy: 'deleted_at DESC');
    return [
      for (final row in rows)
        {
          'id': row['id'],
          'deleted_at': row['deleted_at'],
          'book': (jsonDecode(row['data'] as String) as Map)['book'],
        },
    ];
  }

  Future<void> removeDeletedBook(int id) async {
    final db = await database;
    await db.delete('deleted_books', where: 'id = ?', whereArgs: [id]);
    DatabaseHelper.deletedBooksChanged.notify();
  }

  Future<void> removeAllDeletedBooks() async {
    final db = await database;
    await db.delete('deleted_books');
    DatabaseHelper.deletedBooksChanged.notify();
  }

  /// Drops what was deleted before [cutoff] and returns the ids still held.
  Future<Set<int>> purgeDeletedBooks(DateTime cutoff) async {
    final db = await database;
    final purged = await db.delete('deleted_books',
        where: 'deleted_at < ?', whereArgs: [cutoff.toIso8601String()]);
    if (purged > 0) DatabaseHelper.deletedBooksChanged.notify();
    final rows = await db.query('deleted_books', columns: ['id']);
    return {for (final row in rows) row['id'] as int};
  }

  void _notifyBookMoved() {
    DatabaseHelper.booksChanged.notify();
    DatabaseHelper.sessionsChanged.notify();
    DatabaseHelper.plannerChanged.notify();
    DatabaseHelper.deletedBooksChanged.notify();
  }
}
