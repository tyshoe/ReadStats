import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/services/import_export_service.dart';

import '../../helpers/backup.dart';
import '../../helpers/db_dump.dart';
import '../../helpers/integrity.dart';
import '../../helpers/plugins.dart';
import '../../helpers/test_env.dart';

const _fixtures = 'test/fixtures/imports';

void main() {
  useTestEnv();

  Future<List<ImportCandidate>> read([String file = 'goodreads_export.csv']) async {
    pickFile('$_fixtures/$file');
    return (await backupService().readImport(ImportSource.goodreads))!;
  }

  Matcher refused(String message) => throwsA(isA<ImportFileException>()
      .having((e) => e.message, 'message', contains(message)));

  test('every column ReadStats keeps is read', () async {
    final candidates = await read();
    expect([
      for (final ImportCandidate(book: b, :readCount) in candidates)
        (
          b.title, b.author, b.isbn, b.shelfId, b.rating, //
          b.bookTypeId, b.pageCount, b.dateFinished, readCount,
        ),
    ], [
      ('Emma', 'Jane Austen', '9780000000019', Shelf.finished, 5.0,
        BookType.paperback, 474, '2026-02-20', 2),
      ('The Time Machine, and "Other" Stories', 'H. G. Wells', '',
        Shelf.finished, null, BookType.ebook, 0, null, 2),
      ('Middlemarch', 'George Eliot', '9780000000033', Shelf.currentlyReading,
        null, BookType.hardback, 880, null, 1),
      ('Moby-Dick', 'Herman Melville', '', Shelf.wantToRead, null,
        BookType.paperback, 635, null, 0),
      ('Walden', 'Henry David Thoreau', '', Shelf.unfinished, 2.0,
        BookType.paperback, 352, null, 0),
      // On a shelf of the reader's own, but it has a date read.
      ('Dracula', 'Bram Stoker', '', Shelf.finished, 4.0, BookType.audiobook,
        0, '2025-10-31', 1),
    ]);
    final emma = candidates.first.book;
    expect((emma.seriesName, emma.seriesPosition), ('Highbury', 1));
    expect(emma.userReview, 'Clever.\nFunny, too.');
    expect((emma.dateAdded, emma.firstPublished), ('2026-01-01', 1815));
  });

  test('a file that is not a Goodreads export is refused in words', () async {
    await expectLater(
        read('not_goodreads.csv'), refused('Not a Goodreads export'));

    final empty = await File('${testDir.path}/empty.csv').create();
    pickFile(empty.path);
    await expectLater(backupService().readImport(ImportSource.goodreads),
        refused('No books found'));
  });

  test('books already in the library are pointed out', () async {
    final db = DatabaseHelper();
    await db.insertBook({
      'title': 'Emma, annotated',
      'author': 'J. Austen',
      'isbn': '978-0-00-000001-9',
    });
    await db.insertBook({'title': 'MOBY-DICK', 'author': 'Herman  Melville'});

    expect({
      for (final c in await read())
        if (c.match != null) c.book.title: c.match,
    }, {
      'Emma': ImportMatch.isbn,
      'Moby-Dick': ImportMatch.titleAndAuthor,
    });
  });

  test('only the ticked books come in, with every time they were read',
      () async {
    final ticked = [
      for (final c in await read())
        if (c.book.title != 'Walden') c,
    ];
    final outcome = await backupService()
        .importCandidates(ticked, ImportSource.goodreads);
    expect((outcome.books, outcome.failed), (5, 0));

    final library = await dumpLibrary();
    expect({
      for (final b in library['books']!)
        b['title']: [
          for (final r in library['reads']!)
            if (r['book_id'] == b['id']) r['finished_at'],
        ],
    }, {
      'Emma': unorderedEquals([null, startsWith('2026-02-20')]),
      'The Time Machine, and "Other" Stories': [null, null],
      'Middlemarch': [null],
      'Moby-Dick': isEmpty,
      'Dracula': [startsWith('2025-10-31')],
    });
    expect(await readProblems(), isEmpty);
  });
}
