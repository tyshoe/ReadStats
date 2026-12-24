import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/read_repository.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/utils/series_title.dart';

import '../../helpers/backup.dart';
import '../../helpers/plugins.dart';
import '../../helpers/test_env.dart';

void main() {
  useTestEnv();

  test('a Goodreads export read back gives the same books', () async {
    acceptShares();
    final service = backupService();
    expect((await service.loadDemoData()).success, isTrue);
    final db = await DatabaseHelper().database;
    await db.update('books', {'user_review': 'One line,\nand "another"\r\nend'},
        where: 'id = 1');

    final exported = await service.exportGoodreadsCsv();
    expect(exported.success, isTrue, reason: exported.message);
    final books = await BookRepository().getBooks();
    final path = '${(await getTemporaryDirectory()).path}'
        '/readstats_goodreads_export.csv';
    // Open Library reads the same file, and splits it on line breaks.
    expect(File(path).readAsLinesSync(), hasLength(books.length + 1));

    final finishes = <int, int>{};
    for (final read in await ReadRepository().getAllReads()) {
      if (read.isFinished) {
        finishes.update(read.bookId, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    pickFile(path);
    final back = (await service.readImport(ImportSource.goodreads))!;
    expect([
      for (final ImportCandidate(book: b, :readCount) in back)
        (b.title, b.author, _isbn(b.isbn), b.shelfId, b.rating, readCount),
    ], [
      for (final b in books)
        (
          // A series typed into the title is taken out, as from Goodreads.
          SeriesTitle.parse(b.title)?.title ?? b.title,
          b.author, _isbn(b.isbn), b.shelfId,
          // Goodreads only has whole stars, and 0 of them is "not rated".
          switch (b.rating?.round()) {
            final stars? when stars > 0 => stars.toDouble(),
            _ => null,
          },
          finishes[b.id] ?? 0,
        ),
    ]);
  });
}

/// The nine digits an ISBN-10 and its ISBN-13 share.
String _isbn(String? isbn) {
  final digits = (isbn ?? '').replaceAll(RegExp('[^0-9Xx]'), '');
  return digits.isEmpty
      ? ''
      : digits.substring(digits.length - 10, digits.length - 1);
}
