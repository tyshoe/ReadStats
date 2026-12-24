import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/session.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/services/recap_store.dart';
import 'package:read_stats/data/services/top_books_store.dart';

import '../../helpers/backup.dart';
import '../../helpers/test_env.dart';

void main() {
  useTestEnv();

  // The stores outlive a test; its preferences don't.
  setUp(() async {
    await RecapStore.instance.load();
    await TopBooksStore.instance.load();
  });

  Future<int> addBook(String title, List<int> cover) async {
    final id = await DatabaseHelper().insertBook({'title': title});
    final covers = await CoverService.coversDirectory();
    await File(p.join(covers.path, '$id.jpg')).writeAsBytes(cover);
    await DatabaseHelper().updateCoverPath(id, '$id.jpg');
    await SessionRepository().addSessionsBatch([
      Session(
          bookId: id,
          pagesRead: 10,
          durationMinutes: 20,
          date: '2026-03-0${id}T20:00:00.000'),
    ]);
    return id;
  }

  /// A backup of one library, with [change] made to its tables, then a
  /// different library in its place for a restore to replace.
  Future<String> backupThenMoveOn(
      [void Function(Map<String, String> csvs)? change]) async {
    await addBook('Emma', [0xFF, 0xD8, 1]);
    final contents = await backupService().backupCsvs();
    change?.call(contents.csvs);
    final (:path, covers: _) = await backupService().packBackupZip(
      contents.csvs,
      fileName: 'backup.zip',
      books: contents.books,
      sessions: contents.sessions,
    );
    await backupService().deleteAllData();
    final id = await addBook('Persuasion', [0xFF, 0xD8, 2, 2]);
    await TopBooksStore.instance.setBookOfYear(2025, id);
    return path;
  }

  /// Restores [path], which must fail in words for the reader and leave the
  /// library, its covers and its lists alone.
  Future<void> expectRefused(String path, String message) async {
    final before = await dumpEverything();
    final result = await backupService().restoreBackupFile(path);
    expect(result.success, isFalse);
    expect(result.message, '$message Your library wasn’t changed.');
    expect(await dumpEverything(), before);
    // Nothing left behind for the next launch to act on.
    expect(File('${testDir.path}/books.db.before_restore').existsSync(),
        isFalse);
    final covers = (await CoverService.coversDirectory()).path;
    expect(Directory('${covers}_restore').existsSync(), isFalse);
    expect(Directory('${covers}_previous').existsSync(), isFalse);
  }

  const notABackup = 'This file isn’t a ReadStats backup.';

  test('a backup cut short is refused, when made and when restored', () async {
    final path = await backupThenMoveOn();
    final whole = await File(path).readAsBytes();
    // 22: the end record, which says where everything in the zip is.
    for (final length in [whole.length - 22, whole.length ~/ 2, 10, 0]) {
      final cut = await File('${testDir.path}/cut.zip')
          .writeAsBytes(whole.sublist(0, length));
      await expectLater(
        backupService()
            .checkBackupZip(cut.path, books: 1, sessions: 1, covers: 1),
        throwsA(isA<BackupFormatException>()),
        reason: '$length of ${whole.length} bytes',
      );
      await expectRefused(cut.path, notABackup);
    }
  });

  test('a zip without a book list is refused', () async {
    final path = await backupThenMoveOn((csvs) => csvs.remove('books_data.csv'));
    await expectRefused(path, notABackup);
  });

  test('a file that is not a zip is refused', () async {
    await backupThenMoveOn();
    final file = await File('${testDir.path}/holiday.zip')
        .writeAsString('Dear diary, today I read a book.');
    await expectRefused(file.path, notABackup);
  });

  test('a session row that cannot be read is skipped, the rest restored',
      () async {
    final path = await backupThenMoveOn((csvs) =>
        csvs.update('sessions_data.csv', (csv) => '$csv\r\n#@!,garbled'));

    final result = await backupService().restoreBackupFile(path);
    expect(result.success, isTrue, reason: result.message);
    expect(result.summary!.skipped, 1);
    expect(result.summary!.sessions, 1);
    final after = await dumpEverything();
    expect((after['books']! as List).single['title'], 'Emma');
    expect((after['sessions']! as List).single['date'],
        '2026-03-01T20:00:00.000');
  });

  test('a restore that fails partway puts everything back', () async {
    // A session of a book the backup doesn't have: found after the library
    // has been emptied and the backup's books are in.
    final path = await backupThenMoveOn((csvs) => csvs.update(
        'sessions_data.csv',
        (csv) => '$csv\r\n99,99,10,20,2026-03-09T20:00:00.000,,,,,,'));
    await expectRefused(path, 'Something went wrong while restoring.');
  });
}
