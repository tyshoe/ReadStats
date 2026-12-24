import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/read_repository.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/services/recap_store.dart';
import 'package:read_stats/data/services/top_books_store.dart';

import '../../helpers/backup.dart';
import '../../helpers/db_dump.dart';
import '../../helpers/test_env.dart';

/// As app 1.1.0 wrote them: no reads, series or goals, and nothing in the
/// zip to say when it was made.
const _books = '''
id,title,author,word_count,page_count,rating,is_complete,is_favorite,book_type_id,date_added,date_started,date_finished,isbn,user_review,duration_minutes,shelf_id,cover_path,open_library_key
1,Emma,Jane Austen,,474,4.5,true,true,1,2026-01-01T00:00:00.000,2026-02-01T00:00:00.000,2026-02-20T00:00:00.000,,"Clever, and funny",,3,/data/user/0/old/covers/1.jpg,
2,The Time Machine,H. G. Wells,,118,,false,false,1,2026-01-02T00:00:00.000,2026-07-01T00:00:00.000,,,,,1,,
3,Middlemarch,George Eliot,,880,,false,false,2,2026-01-03T00:00:00.000,,,,,,2,,
4,Moby-Dick,Herman Melville,,635,2.0,true,false,1,2026-01-04T00:00:00.000,2026-03-01T00:00:00.000,2026-03-09T00:00:00.000,,,,4,,
5,The Sign of the Four,Arthur Conan Doyle,,160,5.0,true,false,1,2026-01-05T00:00:00.000,2026-04-01T00:00:00.000,2026-04-10T00:00:00.000,,,,1,,
''';
const _sessions = '''
session_id,book_id,pages_read,duration_minutes,date,notes
1,1,474,600,2026-02-20T20:00:00.000,
2,2,30,40,2026-07-01T20:00:00.000,A good start
3,5,160,200,2026-04-10T20:00:00.000,
4,5,20,25,2026-06-05T20:00:00.000,
''';

/// Each book's reads: status, start, finish, rating and its session.
const _reads = <String, List<(int, String?, String?, double?, int?)>>{
  'Emma': [
    (ReadStatus.finished, '2026-02-01', '2026-02-20', 4.5, 1),
  ],
  'The Time Machine': [
    (ReadStatus.reading, '2026-07-01', null, null, 2),
  ],
  'Middlemarch': [],
  'Moby-Dick': [
    (ReadStatus.abandoned, '2026-03-01', '2026-03-09', 2.0, null),
  ],
  // On Reading with a finish date: being read again.
  'The Sign of the Four': [
    (ReadStatus.finished, '2026-04-01', '2026-04-10', 5.0, 3),
    (ReadStatus.reading, '2026-06-05', null, null, 4),
  ],
};

void main() {
  useTestEnv();

  // The stores outlive a test; its preferences don't.
  setUp(() async {
    await RecapStore.instance.load();
    await TopBooksStore.instance.load();
  });

  /// Checks the library is [_books].
  Future<void> expectOldBooks() async {
    final books = await BookRepository().getBooks();
    expect({for (final b in books) b.title: b.shelfId}, {
      'Emma': Shelf.finished,
      'The Time Machine': Shelf.currentlyReading,
      'Middlemarch': Shelf.wantToRead,
      'Moby-Dick': Shelf.unfinished,
      'The Sign of the Four': Shelf.currentlyReading,
    });
    final emma = books.singleWhere((b) => b.title == 'Emma');
    expect(emma.userReview, 'Clever, and funny');
    expect(emma.isFavorite, isTrue);
    expect(emma.coverPath, '1.jpg');
  }

  test('a backup from before rereads restores with reads made from its books',
      () async {
    final path = '${testDir.path}/old.zip';
    final cover = [0xFF, 0xD8, 1];
    final archive = Archive()
      ..addFile(ArchiveFile.string('books_data.csv', _crlf(_books)))
      ..addFile(ArchiveFile.string('sessions_data.csv', _crlf(_sessions)))
      ..addFile(ArchiveFile('covers/1.jpg', cover.length, cover));
    await File(path).writeAsBytes(ZipEncoder().encode(archive)!);

    final result = await backupService().restoreBackupFile(path);
    expect(result.success, isTrue, reason: result.message);
    expect(result.summary!.skipped, 0);
    await expectOldBooks();
    final sessions = (await dumpLibrary())['sessions']!;
    String? day(String? date) => date?.split('T').first;
    for (final book in await BookRepository().getBooks()) {
      expect([
        for (final r in await ReadRepository().getReads(book.id!))
          (
            r.status,
            day(r.startedAt),
            day(r.finishedAt),
            r.rating,
            sessions.singleWhere((s) => s['read_id'] == r.id,
                orElse: () => const {})['id'],
          ),
      ], _reads[book.title], reason: book.title);
    }
    expect(((await dumpEverything())['covers']! as Map).keys, ['1.jpg']);
  });

  test('a lone CSV of books from the first versions is imported', () async {
    final path = '${testDir.path}/books_data.csv';
    await File(path).writeAsString(_crlf(_books));
    expect(ImportExportService.isLegacyCsv(path), isTrue);

    final result = await backupService().importLegacyCsvFile(path);
    expect(result.message, 'Imported 5 books.');
    await expectOldBooks();
    expect({
      for (final book in await BookRepository().getBooks())
        book.title: [
          for (final r in await ReadRepository().getReads(book.id!)) r.status,
        ],
    }, {
      for (final MapEntry(key: title, value: reads) in _reads.entries)
        title: [for (final read in reads) read.$1],
    });
  });
}

/// The line ends the app's exports have, without a last one.
String _crlf(String csv) => csv.trim().replaceAll('\n', '\r\n');
