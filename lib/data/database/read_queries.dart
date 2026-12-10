part of 'database_helper.dart';

/// Reads: each time through a book (see `Read`), and everything that writes
/// the book columns mirroring them.
///
/// Every change to a book's reading state goes through here, in one
/// transaction: the reads, the sessions' `read_id`, the book's mirrored
/// columns (`BookMirror`) and its shelf. Nothing else writes those columns.
extension ReadQueries on DatabaseHelper {
  /// One book's reads, oldest first.
  Future<List<Read>> getReadsForBook(int bookId) async {
    return ReadHistory.ordered(await _readsOf(await database, bookId));
  }

  /// Every read, for backups.
  Future<List<Read>> getAllReads() async {
    final db = await database;
    final rows = await db.query('reads', orderBy: 'book_id, id');
    return rows.map(Read.fromMap).toList();
  }

  /// The day of the first session of [bookId]'s read going on now (or about
  /// to start); see [ReadMoves.firstSessionSince].
  Future<DateTime?> firstSessionOfCurrentRead(int bookId) async {
    final db = await database;
    final state = await _readState(db, bookId);
    return state == null ? null : ReadMoves.firstSessionSince(state);
  }

  /// Applies a change to one book's reads, decided by [plan] from its current
  /// state, and returns the book row as it now is (without joined names).
  Future<Map<String, dynamic>?> changeReads(
    int bookId,
    ReadPlan Function(BookReadState state) plan,
  ) async {
    final db = await database;
    final row = await db.transaction((txn) async {
      final state = await _readState(txn, bookId);
      if (state == null) return null;
      await _applyReadPlan(txn, state, plan(state));
      return (await txn.query('books', where: 'id = ?', whereArgs: [bookId]))
          .firstOrNull;
    });
    DatabaseHelper.booksChanged.notify();
    DatabaseHelper.sessionsChanged.notify();
    return row;
  }

  /// Edits one read of [bookId]; see [ReadMoves.edit].
  Future<void> editRead(
    int bookId,
    int readId, {
    required String? startedAt,
    required String? finishedAt,
    int? status,
    required double? rating,
  }) =>
      changeReads(
          bookId,
          (s) => ReadMoves.edit(s, readId,
              startedAt: startedAt,
              finishedAt: finishedAt,
              status: status,
              rating: rating));

  /// Deletes one read of [bookId] and its sessions; see [ReadMoves.delete].
  Future<void> deleteRead(int bookId, int readId) =>
      changeReads(bookId, (s) => ReadMoves.delete(s, readId));

  /// Saves [session] — a new one, or an edit when it has an id — and applies
  /// the shelf move a session page made with it, in one transaction, so a
  /// session is never left without its read. Returns the session's id.
  Future<int> saveSessionWithMove(
    Session session, {
    int? shelfId,
    Map<String, String?> dates = const {},
    required DateTime day,
  }) async {
    final db = await database;
    final isNew = session.id == null;
    final id = await db.transaction((txn) async {
      final state = await _readState(txn, session.bookId);
      if (state != null) {
        await _applyReadPlan(
          txn,
          state,
          ReadMoves.move(state,
              shelfId: shelfId,
              dates: dates,
              day: day,
              now: DateTime.now(),
              pendingSession: isNew),
        );
      }
      return isNew
          ? _insertSession(txn, session.toMap())
          : _updateSession(txn, session.toMap());
    });
    DatabaseHelper.booksChanged.notify();
    DatabaseHelper.sessionsChanged.notify();
    return id;
  }

  /// Adds a read for every book that has none but whose row says it was
  /// read, and gives every session without a read the one it belongs to —
  /// after a restore or import has written rows in the old shape. With
  /// [moveShelves], a To Read book with a finish date moves to Finished (the
  /// migration and old backups); live imports keep the shelf they chose.
  /// Returns how many books changed.
  Future<int> deriveMissingReads({bool moveShelves = false}) async {
    final db = await database;
    final changed = await db.transaction(
        (txn) => _deriveMissingReads(txn, moveShelves: moveShelves));
    if (changed > 0) {
      DatabaseHelper.booksChanged.notify();
      DatabaseHelper.sessionsChanged.notify();
    }
    return changed;
  }

  /// Inserts restored reads as they are, then checks every book against
  /// [ReadIntegrity]. A book that fails has its reads made again from its
  /// row. Returns how many books had to be.
  Future<int> restoreReads(List<Read> reads, Map<int, int> sessionReads) async {
    final db = await database;
    final rebuilt = await db.transaction((txn) async {
      // Reads of books the backup doesn't hold, and session links to reads
      // of another book, are dropped; the check below rebuilds what's left
      // short.
      final books = {
        for (final r in await txn.query('books', columns: ['id']))
          r['id'] as int,
      };
      final readBook = <int, int>{};
      final batch = txn.batch();
      for (final r in reads) {
        if (!books.contains(r.bookId)) continue;
        batch.insert('reads', r.toMap(),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        if (r.id case final id?) readBook[id] = r.bookId;
      }
      await batch.commit(noResult: true);

      final sessionBook = {
        for (final s in await txn.query('sessions', columns: ['id', 'book_id']))
          s['id'] as int: s['book_id'] as int,
      };
      final links = txn.batch();
      for (final MapEntry(key: session, value: read) in sessionReads.entries) {
        final book = sessionBook[session];
        if (book == null || readBook[read] != book) continue;
        links.update('sessions', {'read_id': read},
            where: 'id = ?', whereArgs: [session]);
      }
      await links.commit(noResult: true);
      // Sessions the backup didn't place go in the read their date falls in,
      // and books it holds no reads for get theirs from the row — before the
      // check, which would otherwise find them unplaced.
      await _deriveMissingReads(txn, moveShelves: true, check: false);

      var rebuilt = 0;
      final ids = await txn.rawQuery('SELECT DISTINCT book_id FROM reads');
      for (final row in ids) {
        final bookId = row['book_id'] as int;
        final state = await _readState(txn, bookId);
        if (state == null) continue;
        final problems = ReadIntegrity.check(state.book, state.reads, [
          for (final s in state.sessions) (id: s.id, readId: s.readId),
        ]);
        if (problems.isEmpty) continue;
        if (kDebugMode) print('Restore: rebuilding reads, ${problems.join('; ')}');
        await txn.delete('reads', where: 'book_id = ?', whereArgs: [bookId]);
        rebuilt++;
      }
      await _deriveMissingReads(txn, moveShelves: true);
      return rebuilt;
    });
    DatabaseHelper.booksChanged.notify();
    DatabaseHelper.sessionsChanged.notify();
    return rebuilt;
  }
}

/// One book's reads, as stored (unordered).
Future<List<Read>> _readsOf(DatabaseExecutor ex, int bookId) async => [
      for (final r
          in await ex.query('reads', where: 'book_id = ?', whereArgs: [bookId]))
        Read.fromMap(r),
    ];

/// One book's row, reads and sessions, or null if there's no such book.
Future<BookReadState?> _readState(DatabaseExecutor ex, int bookId) async {
  final rows = await ex.query('books', where: 'id = ?', whereArgs: [bookId]);
  if (rows.isEmpty) return null;
  final reads = await _readsOf(ex, bookId);
  final sessions = await ex.query('sessions',
      columns: ['id', 'date', 'read_id'],
      where: 'book_id = ?',
      whereArgs: [bookId]);
  return BookReadState(
    book: rows.first,
    reads: reads,
    sessions: [
      for (final s in sessions)
        (
          id: s['id'] as int,
          date: '${s['date'] ?? ''}',
          readId: s['read_id'] as int?,
        ),
    ],
  );
}

/// Writes [plan] for the book in [state]: reads, sessions' reads, the book's
/// mirrored columns and shelf. In debug builds, checks the result.
Future<void> _applyReadPlan(
  DatabaseExecutor ex,
  BookReadState state,
  ReadPlan plan, {
  bool check = true,
}) async {
  for (final id in plan.deletedSessions) {
    await ex.delete('sessions', where: 'id = ?', whereArgs: [id]);
  }
  final keep = {for (final r in plan.reads) ?r.id};
  for (final r in state.reads) {
    if (r.id != null && !keep.contains(r.id)) {
      await ex.delete('reads', where: 'id = ?', whereArgs: [r.id]);
    }
  }

  final stored = <Read>[];
  final before = {for (final r in state.reads) ?r.id: r};
  for (final r in plan.reads) {
    final read = r.copyWith(bookId: state.bookId);
    if (read.id == null) {
      final id = await ex.insert('reads', read.toMap());
      stored.add(read.copyWith(id: id));
    } else {
      final old = before[read.id];
      if (old == null || !mapEquals(old.toMap(), read.toMap())) {
        await ex.update('reads', read.toMap(),
            where: 'id = ?', whereArgs: [read.id]);
      }
      stored.add(read);
    }
  }

  for (final MapEntry(key: sessionId, value: index) in plan.sessionReads.entries) {
    await ex.update('sessions', {'read_id': stored[index].id},
        where: 'id = ?', whereArgs: [sessionId]);
  }

  final updates = <String, Object?>{
    ...plan.bookWrites,
    ...?BookMirror.of(stored),
    'shelf_id': ?plan.shelfId,
  };
  final changed = {
    for (final MapEntry(:key, :value) in updates.entries)
      if (!BookMirror.matches({key: state.book[key]}, {key: value}) ||
          key == 'shelf_id' && state.book[key] != value)
        key: value,
  };
  if (changed.isNotEmpty) {
    await ex.update('books', changed,
        where: 'id = ?', whereArgs: [state.bookId]);
  }
  // Finished books don't belong in the reading planner.
  if (plan.shelfId == Shelf.finished) {
    await ex.delete('planner_books',
        where: 'book_id = ?', whereArgs: [state.bookId]);
  }

  if (check && kDebugMode) {
    final after = await _readState(ex, state.bookId);
    if (after != null) {
      final problems = ReadIntegrity.check(after.book, after.reads, [
        for (final s in after.sessions) (id: s.id, readId: s.readId),
      ]);
      if (problems.isNotEmpty) {
        throw StateError('Reads out of step: ${problems.join('; ')}');
      }
    }
  }
}

/// See [ReadQueries.deriveMissingReads]. Also the v19 migration.
Future<int> _deriveMissingReads(
  DatabaseExecutor ex, {
  required bool moveShelves,
  bool check = true,
}) async {
  final now = DateTime.now();
  final books = await ex.query('books');
  final readRows = await ex.query('reads');
  final sessionRows =
      await ex.query('sessions', columns: ['id', 'book_id', 'date', 'read_id']);

  final readsByBook = <int, List<Read>>{};
  for (final r in readRows.map(Read.fromMap)) {
    readsByBook.putIfAbsent(r.bookId, () => []).add(r);
  }
  final sessionsByBook = <int, List<SessionLink>>{};
  for (final s in sessionRows) {
    final bookId = s['book_id'];
    if (bookId is! int) continue;
    sessionsByBook.putIfAbsent(bookId, () => []).add((
      id: s['id'] as int,
      date: '${s['date'] ?? ''}',
      readId: s['read_id'] as int?,
    ));
  }

  var changed = 0;
  for (final book in books) {
    final bookId = book['id'] as int;
    final reads = readsByBook[bookId] ?? const <Read>[];
    final sessions = sessionsByBook[bookId] ?? const <SessionLink>[];
    final state =
        BookReadState(book: book, reads: reads, sessions: sessions);
    ReadPlan plan;
    if (reads.isEmpty) {
      plan = ReadsFromBookRow.derive(book, sessions, now: now);
      if (plan.reads.isEmpty) continue;
      if (!moveShelves && plan.shelfId != null) {
        plan = ReadPlan(reads: plan.reads, sessionReads: plan.sessionReads);
      }
    } else {
      final assigned = ReadPlan.assignSessions(reads, sessions);
      if (assigned.isEmpty) continue;
      plan = ReadPlan(reads: reads, sessionReads: assigned);
    }
    await _applyReadPlan(ex, state, plan, check: check);
    changed++;
  }
  return changed;
}

/// Inserts a session, giving it the read it belongs to if it has none.
Future<int> _insertSession(DatabaseExecutor ex, Map<String, dynamic> session) async {
  final map = {...session}..remove('id');
  if (session['id'] != null) map['id'] = session['id'];
  if (map['read_id'] == null) {
    final bookId = map['book_id'] as int?;
    if (bookId != null) {
      final read =
          ReadHistory.forSession(await _readsOf(ex, bookId), map['date']);
      if (read != null) map['read_id'] = read.id;
    }
  }
  return ex.insert('sessions', map);
}

/// Updates a session. Its read is kept, whatever the edit — a session moves
/// to another read only when the reader moves it — unless the session moved
/// to another book, where it takes the read of that book it belongs to.
Future<int> _updateSession(DatabaseExecutor ex, Map<String, dynamic> session) async {
  final id = session['id'] as int;
  final map = {...session}..remove('read_id');
  final stored = await ex.query('sessions',
      columns: ['book_id'], where: 'id = ?', whereArgs: [id]);
  final bookId = map['book_id'];
  if (stored.isNotEmpty && bookId is int && stored.first['book_id'] != bookId) {
    map['read_id'] =
        ReadHistory.forSession(await _readsOf(ex, bookId), map['date'])?.id;
  }
  await ex.update('sessions', map, where: 'id = ?', whereArgs: [id]);
  return id;
}
