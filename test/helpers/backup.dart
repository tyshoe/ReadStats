import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/goal_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/services/recap_store.dart';
import 'package:read_stats/data/services/top_books_store.dart';

import 'db_dump.dart';

ImportExportService backupService() => ImportExportService(
      bookRepository: BookRepository(),
      sessionRepository: SessionRepository(),
      tagRepository: TagRepository(),
      goalRepository: GoalRepository(),
    );

/// Packs the library as the app does, checks it, and returns the zip's path.
Future<String> makeBackup() async {
  final service = backupService();
  final contents = await service.backupCsvs();
  final (:path, :covers) = await service.packBackupZip(
    contents.csvs,
    fileName: 'backup.zip',
    books: contents.books,
    sessions: contents.sessions,
  );
  await service.checkBackupZip(path,
      books: contents.books, sessions: contents.sessions, covers: covers);
  return path;
}

/// Everything a backup should bring back, for comparing before and after: the
/// tables, the covers by file name, Wrapped's picks and the top books.
Future<Map<String, Object?>> dumpEverything() async => {
      ...await dumpLibrary(),
      'covers': await _covers(),
      'wrapped picks': RecapStore.instance.bookOfYearPicks,
      'top books': TopBooksStore.instance.lists.value,
    };

Future<Map<String, String>> _covers() async {
  final files = (await CoverService.coversDirectory())
      .listSync()
      .whereType<File>()
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  return {
    for (final file in files)
      p.basename(file.path): base64Encode(file.readAsBytesSync()),
  };
}
