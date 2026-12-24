import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/session.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/models/tag.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/read_repository.dart';
import 'package:read_stats/data/repositories/series_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';

import '../../helpers/db_dump.dart';
import '../../helpers/test_env.dart';

void main() {
  useTestEnv();

  final books = BookRepository();

  /// A finished book with two reads, a session in each, a tag and a series.
  Future<int> addEmma() async {
    final book = Book(
      title: 'Emma',
      author: 'Jane Austen',
      wordCount: 0,
      pageCount: 474,
      rating: 5,
      isFavorite: true,
      bookTypeId: 1,
      dateAdded: '2025-01-01',
      dateStarted: '2026-02-01',
      dateFinished: '2026-02-20',
      shelfId: Shelf.finished,
      seriesName: 'Highbury',
      seriesPosition: 1,
    );
    await SeriesRepository().resolveNames([book]);
    final id = await books.addBook(book);
    await SessionRepository().addSessionsBatch([
      for (final day in ['2025-03-05', '2026-02-10'])
        Session(
          bookId: id,
          pagesRead: 40,
          durationMinutes: 60,
          date: '${day}T20:00:00.000',
          notes: 'Read on $day',
        ),
    ]);
    await ReadRepository().importReads(id, [
      for (final (start, end, stars) in [
        ('2025-03-01', '2025-03-20', 3.5),
        ('2026-02-01', '2026-02-20', 5.0),
      ])
        Read(
          bookId: id,
          status: ReadStatus.finished,
          startedAt: start,
          finishedAt: end,
          rating: stars,
          review: 'Finished $end',
          createdAt: '${start}T00:00:00.000',
        ),
    ]);
    final tag = await TagRepository().createTag(Tag(name: 'classics'));
    await TagRepository().addTagsToBook(id, {tag});
    return id;
  }

  test('a deleted book comes back whole', () async {
    final id = await addEmma();
    final before = await dumpLibrary();
    expect(before['reads'], hasLength(2));
    expect({for (final s in before['sessions']!) s['read_id']}, hasLength(2),
        reason: 'a session in each read');

    await books.deleteBooks([id]);
    final gone = await dumpLibrary();
    for (final table in ['books', 'reads', 'sessions', 'book_tags']) {
      expect(gone[table], isEmpty, reason: table);
    }
    expect((await books.getDeletedBooks()).single.title, 'Emma');

    expect(await books.restoreDeletedBook(id), isTrue);
    expect(await dumpLibrary(), before);
  });

  test('a book deleted before a column was dropped still comes back', () async {
    final id = await addEmma();
    final before = await dumpLibrary();
    await books.deleteBooks([id]);
    final db = await DatabaseHelper().database;
    final data = jsonDecode(
        (await db.query('deleted_books')).single['data']! as String) as Map;
    (data['book'] as Map)['is_complete'] = 1;
    await db.update('deleted_books', {'data': jsonEncode(data)});

    expect(await books.restoreDeletedBook(id), isTrue);
    expect(await dumpLibrary(), before);
  });

  test('deleting for good leaves nothing of the book', () async {
    final id = await addEmma();
    await books.deleteBooks([id]);
    await books.deletePermanently(id);

    expect(await books.getDeletedBooks(), isEmpty);
    expect(await books.restoreDeletedBook(id), isFalse);
    final after = await dumpLibrary();
    for (final table in ['books', 'reads', 'sessions', 'book_tags']) {
      expect(after[table], isEmpty, reason: table);
    }
  });

  test('only books deleted before the cutoff are cleared out', () async {
    final cutoff = DateTime(2026, 3, 1, 12);
    final ids = [
      for (final at in [
        cutoff.subtract(const Duration(milliseconds: 1)),
        cutoff,
      ])
        await () async {
          final id = await DatabaseHelper().insertBook({'title': '$at'});
          await books.deleteBooks([id], deletedAt: at);
          return id;
        }(),
    ];
    expect(await DatabaseHelper().purgeDeletedBooks(cutoff), {ids.last});
  });
}
