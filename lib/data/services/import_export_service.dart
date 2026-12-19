import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show FileImage, PaintingBinding;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:read_stats/data/demo/demo_covers.dart';
import 'package:read_stats/data/demo/demo_data.dart';
import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/models/book_tag.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/session.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/models/tag.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/goal_repository.dart';
import 'package:read_stats/data/repositories/planner_repository.dart';
import 'package:read_stats/data/repositories/read_repository.dart';
import 'package:read_stats/data/repositories/series_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/data/services/recap_store.dart';
import 'package:read_stats/data/services/top_books_store.dart';
import 'package:read_stats/data/utils/date_utils.dart';
import 'package:read_stats/data/utils/series_title.dart';
import 'package:read_stats/domain/imported_reads.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart' show Database, openDatabase;

part 'import_export_archive.dart';
part 'import_export_bookmory.dart';
part 'import_export_goodreads.dart';

class ImportExportResult {
  final bool success;
  final String message;

  /// For a restore that landed: what it brought back.
  final RestoreSummary? summary;

  /// Not a failure: the reader backed out (closed the share sheet).
  final bool cancelled;

  const ImportExportResult({
    required this.success,
    required this.message,
    this.summary,
    this.cancelled = false,
  });
}

/// How far along an import is, for the screen that started it.
class ImportProgress {
  /// What is happening now: "Restoring covers · 12 of 69".
  final String label;

  /// How much of the whole import is done, 0 to 1 — or null while there is
  /// nothing to count yet.
  final double? fraction;

  /// For a restore: which step it is on, how far along that step is (0 to
  /// 1, or null when it can't be counted), and its count in words ("12 of
  /// 69", "3.1 of 8.6 MB").
  final RestoreStep? step;
  final double? stepFraction;
  final String? detail;

  const ImportProgress(
    this.label, [
    this.fraction,
  ])  : step = null,
        stepFraction = null,
        detail = null;

  const ImportProgress.step(
    this.label, {
    required RestoreStep this.step,
    this.fraction,
    this.stepFraction,
    this.detail,
  });
}

typedef ImportProgressCallback = void Function(ImportProgress progress);

class ImportExportService {
  final BookRepository bookRepository;
  final SessionRepository sessionRepository;
  final TagRepository tagRepository;
  final GoalRepository goalRepository;

  ImportExportService({
    required this.bookRepository,
    required this.sessionRepository,
    required this.tagRepository,
    required this.goalRepository,
  });

  // ─── DELETE ───────────────────────────────────────────────────────────────

  Future<ImportExportResult> deleteAllData() async {
    try {
      await bookRepository.deleteAllBooks();
      await tagRepository.deleteAllTags();
      await goalRepository.deleteAllGoals();
      // By book id, so they would point at whatever books come next.
      await RecapStore.instance.replaceBookOfYearPicks(const {});
      await TopBooksStore.instance.replaceAll(const {});
      await AnalyticsService.instance.setDemoLibrary(false);
      return const ImportExportResult(success: true, message: 'All data deleted.');
    } catch (e) {
      if (kDebugMode) print('Delete error: $e');
      return ImportExportResult(success: false, message: 'Delete failed: $e');
    }
  }

  // ─── DEMO ─────────────────────────────────────────────────────────────────

  /// Replace everything with the generated demo library (see [DemoData]).
  ///
  /// With [onlyIfEmpty], refuses when the library already has books — the
  /// onboarding entry, which has no confirmation step of its own.
  Future<ImportExportResult> loadDemoData({
    bool onlyIfEmpty = false,
    ImportProgressCallback? onProgress,
  }) async {
    try {
      if (onlyIfEmpty && (await bookRepository.getBooks()).isNotEmpty) {
        return const ImportExportResult(
          success: false,
          message: 'Your library already has books. '
              'Load demo data from Settings to replace them.',
        );
      }

      onProgress?.call(const ImportProgress('Clearing your library…'));
      final wipe = await deleteAllData();
      if (!wipe.success) return wipe;

      final demo = DemoData.generate(DateTime.now());

      // Goals first, as in a restore: screens reload goals when books change.
      await goalRepository.restoreBackupRows(demo.goals, demo.goalTargets);
      await tagRepository.addTagsBatch(demo.tags);

      // Downloaded a few at a time — quick enough, and gentle on Open Library.
      final coversDir = await CoverService.coversDirectory();
      final withCovers = [
        ...demo.books,
        for (final (book, _) in demo.recentlyDeleted) book,
      ].where((b) => b.coverPath != null).toList();
      for (var i = 0; i < withCovers.length; i += 6) {
        // The downloads are nearly all of the wait.
        onProgress?.call(ImportProgress(
          'Fetching covers · $i of ${withCovers.length}',
          0.9 * i / withCovers.length,
        ));
        await Future.wait(withCovers.skip(i).take(6).map((book) async {
          final file = File(p.join(coversDir.path, book.coverPath!));
          await file.writeAsBytes(await DemoCovers.obtain(
            url: demo.coverUrls[book.id],
            title: book.title,
            author: book.author,
            square: book.coverShape == CoverShape.square,
          ));
          // Reloading the demo rewrites the same paths.
          await FileImage(file).evict();
        }));
      }

      onProgress
          ?.call(const ImportProgress('Adding books and sessions…', 0.9));
      await SeriesRepository().resolveNames(demo.books);
      // Reads after sessions, as in a restore, so each session lands in its
      // read.
      await bookRepository.addBooksBatch(demo.books, deriveReads: false);
      await sessionRepository.addSessionsBatch(demo.sessions);
      // The rereads' histories as a backup holds them; every other book's
      // reads are made from its row.
      await ReadRepository().restoreReads(demo.reads, const {});
      await tagRepository.addBookTagsBatch(demo.bookTags);
      for (final entry in demo.planner) {
        await PlannerRepository().addPlannerRow(entry);
      }
      await TopBooksStore.instance.replaceAll(demo.topBooks);
      await SeriesRepository()
          .restorePlaceholders(demo.seriesPlaceholders);

      for (final (book, daysAgo) in demo.recentlyDeleted) {
        await bookRepository.addBooksBatch([book]);
        await bookRepository.deleteBooks([book.id!],
            deletedAt: DateTime.now().subtract(Duration(days: daysAgo)));
      }

      AnalyticsService.instance.dataImported('demo');
      return ImportExportResult(
        success: true,
        message: 'Demo library loaded: ${demo.books.length} books, '
            '${demo.sessions.length} sessions.',
      );
    } catch (e) {
      if (kDebugMode) print('Demo data error: $e');
      return ImportExportResult(
          success: false, message: 'Loading demo data failed: $e');
    }
  }

  // ─── EXPORT ───────────────────────────────────────────────────────────────

  /// Export everything — the data CSVs plus every cover image — as a
  /// single zip. Bundling the images is what lets covers survive an uninstall:
  /// the CSVs only reference cover filenames, they don't contain the pixels.
  ///
  /// [onProgress] follows each step up to the share sheet; what happens to
  /// the file from there — an upload to a cloud folder, say — is the
  /// receiving app's and can't be seen from here.
  Future<ImportExportResult> exportBackup(
      {BackupProgressCallback? onProgress}) async {
    try {
      onProgress?.call(const BackupProgress(BackupStep.read));
      final clock = Stopwatch()..start();
      final contents = await backupCsvs();

      // Earlier backups stay behind in the temp folder otherwise, each the
      // size of the whole library's covers.
      final tempDir = await getTemporaryDirectory();
      await for (final entity in tempDir.list()) {
        final name = p.basename(entity.path);
        if (entity is File &&
            name.startsWith('readstats_backup_') &&
            name.endsWith('.zip')) {
          await entity.delete();
        }
      }

      final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final (:path, :covers) = await packBackupZip(
        contents.csvs,
        fileName: 'readstats_backup_$stamp.zip',
        books: contents.books,
        sessions: contents.sessions,
        onProgress: onProgress,
      );
      if (kDebugMode) {
        print('Export: packed $covers covers, '
            '${File(path).lengthSync() ~/ 1024} KB, in '
            '${clock.elapsedMilliseconds} ms');
      }
      onProgress?.call(const BackupProgress(BackupStep.check));
      await checkBackupZip(path,
          books: contents.books, sessions: contents.sessions, covers: covers);

      // Over to the share sheet: nothing more to show from here.
      onProgress?.call(const BackupProgress(BackupStep.save));
      final shared =
          await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
      // Backed out of the share sheet: the file went nowhere. ("Unavailable"
      // is a platform that can't tell, so it counts as sent.)
      if (shared.status == ShareResultStatus.dismissed) {
        return const ImportExportResult(
          success: false,
          cancelled: true,
          message: 'Export cancelled. Nothing was saved or sent.',
        );
      }

      AnalyticsService.instance.backupExported();
      return ImportExportResult(
        success: true,
        message: 'Exported ${contents.books} books and $covers covers '
            '(${(File(path).lengthSync() / (1024 * 1024)).toStringAsFixed(1)} MB).',
      );
    } on BackupFormatException catch (e) {
      return ImportExportResult(success: false, message: e.message);
    } catch (e) {
      if (kDebugMode) print('Export error: $e');
      return ImportExportResult(success: false, message: 'Export failed: $e');
    }
  }

  /// The library as a Goodreads library export, to the share sheet: the
  /// CSV Goodreads imports, and Open Library's importer reads as well. Open
  /// Library goes by ISBN alone, so the message counts the books without one.
  Future<ImportExportResult> exportGoodreadsCsv() async {
    try {
      final books = await bookRepository.getBooks();
      final rows = _goodreadsCsvRows(books, await ReadRepository().getAllReads(),
          await tagRepository.getAllBookTags());
      final dir = await getTemporaryDirectory();
      // One fixed name, so each export replaces the last.
      final file = File(p.join(dir.path, 'readstats_goodreads_export.csv'));
      await file
          .writeAsString(const ListToCsvConverter(eol: '\n').convert(rows));
      await SharePlus.instance.share(ShareParams(
          files: [XFile(file.path, mimeType: 'text/csv')]));

      AnalyticsService.instance.goodreadsExported();
      final noIsbn =
          books.where((b) => _GoodreadsExport._isbnDigits(b.isbn).isEmpty).length;
      final total = '${books.length} ${books.length == 1 ? 'book' : 'books'}';
      return ImportExportResult(
        success: true,
        message: noIsbn == 0
            ? 'Exported $total.'
            : 'Exported $total. $noIsbn without an ISBN '
                '${noIsbn == 1 ? "isn't" : "aren't"} imported by Open Library.',
      );
    } catch (e) {
      if (kDebugMode) print('Export error (goodreads): $e');
      return ImportExportResult(success: false, message: 'Export failed: $e');
    }
  }

  /// Every table a backup holds, as CSV text by filename, with how many
  /// books and sessions went in — the part of a backup that is cheap to
  /// build, so the Drive backup can tell from it whether anything changed
  /// before packing the covers.
  ///
  /// The tables are read one by one while the app stays usable, so a save
  /// landing between two reads would give a backup of a library that never
  /// existed — a session without its book. Read again until nothing was
  /// written during the reading.
  Future<BackupContents> backupCsvs() async {
    for (var attempt = 1;; attempt++) {
      final before = await bookRepository.changeCount();
      final contents = await _readBackupCsvs();
      if (await bookRepository.changeCount() == before || attempt == 5) {
        return contents;
      }
      if (kDebugMode) print('Backup: library changed while read, reading again');
    }
  }

  Future<BackupContents> _readBackupCsvs() async {
    final books = await bookRepository.getBooks();
    final sessions = await sessionRepository.getSessions();
    final tags = await tagRepository.getAllTags();
    final bookTags = await tagRepository.getAllBookTagsForExport();
    final (goals, goalTargets) = await goalRepository.getBackupRows();

    final csvs = <String, String>{};
    void addCsv(String name, List<List<String>> rows) =>
        csvs['$name.csv'] = const ListToCsvConverter().convert(rows);

    addCsv('books_data', _booksCsvRows(books));
    addCsv('sessions_data', _sessionsCsvRows(sessions));
    addCsv('reads_data', _readsCsvRows(await ReadRepository().getAllReads()));
    addCsv('tags_data', _tagsCsvRows(tags));
    addCsv('book_tags_data', _bookTagsCsvRows(bookTags));
    addCsv('goals_data', _goalsCsvRows(goals));
    addCsv('goal_target_changes_data', _goalTargetsCsvRows(goalTargets));
    addCsv('series_placeholders_data', [
      ['series_name', 'position', 'title', 'timeline'],
      for (final r in await SeriesRepository().allPlaceholderRows())
        [
          r['series_name'].toString(),
          r['position'].toString(),
          (r['title'] as String?) ?? '',
          r['timeline']?.toString() ?? '',
        ],
    ]);
    addCsv('series_orders_data', [
      ['series_name', 'reading_order'],
      for (final r in await SeriesRepository().readingOrderRows())
        [r['series_name'].toString(), r['reading_order'].toString()],
    ]);
    addCsv('wrapped_picks_data', [
      ['year', 'book_id'],
      for (final e in RecapStore.instance.bookOfYearPicks.entries)
        [e.key.toString(), e.value.toString()],
    ]);
    addCsv('top_books_data', [
      ['list', 'rank', 'book_id'],
      for (final e in TopBooksStore.instance.lists.value.entries)
        for (final (i, id) in e.value.indexed)
          [e.key, (i + 1).toString(), id.toString()],
    ]);
    DateTime? lastSession;
    for (final session in sessions) {
      final date = DateTime.tryParse(session.date);
      if (date != null && (lastSession == null || date.isAfter(lastSession))) {
        lastSession = date;
      }
    }
    return (
      csvs: csvs,
      books: books.length,
      sessions: sessions.length,
      tags: tags.length,
      goals: goals.length,
      lastSession: lastSession,
    );
  }

  /// Packs [csvs] and every cover into [fileName] in the temp folder, with
  /// the packing reported to [onProgress]. [books] and [sessions] are how
  /// many the CSVs hold, written in for a restore to show before it starts.
  /// Returns the zip's path and how many covers went in.
  Future<({String path, int covers})> packBackupZip(
    Map<String, String> csvs, {
    required String fileName,
    required int books,
    required int sessions,
    BackupProgressCallback? onProgress,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final zipPath = p.join(tempDir.path, fileName);
    final coversDir = await CoverService.coversDirectory();
    onProgress?.call(const BackupProgress(BackupStep.pack));
    final port = ReceivePort();
    port.listen((message) {
      final [done as int, total as int] = message as List;
      if (total == 0) return;
      onProgress?.call(BackupProgress(BackupStep.pack,
          fraction: done / total, detail: '$done of $total'));
    });
    try {
      final covers = await _packBackup(zipPath, csvs, coversDir.path,
          (books: books, sessions: sessions), port.sendPort);
      return (path: zipPath, covers: covers);
    } finally {
      port.close();
    }
  }

  /// Opens the packed backup at [path] again and makes sure it holds what
  /// went in, before it goes anywhere — above all before it replaces an
  /// older backup. Throws [BackupFormatException] if not. Returns how many
  /// books' covers it holds, leaving out the uncropped originals.
  Future<int> checkBackupZip(
    String path, {
    required int books,
    required int sessions,
    required int covers,
  }) async {
    final summary = await _readBackupSummary(path);
    if (summary == null ||
        summary.books != books ||
        summary.sessions != sessions ||
        summary.files != covers) {
      if (kDebugMode) {
        print('Backup check failed: expected $books/$sessions/$covers, '
            'read ${summary?.books}/${summary?.sessions}/${summary?.files}');
      }
      throw const BackupFormatException(
          'The backup came out incomplete, so it wasn’t saved. '
          'Try again, and if it keeps happening, check your free space.');
    }
    return summary.covers;
  }

  List<List<String>> _booksCsvRows(List<Book> books) {
    return [
      [
        'id', 'title', 'author', 'word_count', 'page_count', 'rating',
        'is_complete', 'is_favorite', 'book_type_id', 'date_added',
        'date_started', 'date_finished', 'isbn', 'user_review',
        'duration_minutes', 'shelf_id', 'cover_path', 'open_library_key',
        'cover_shape', 'narrator', 'series_name', 'series_position',
        'price_paid', 'date_purchased', 'open_library_edition_key',
        'edition_publisher', 'edition_year', 'first_published',
        'series_timeline', 'description', 'language',
      ],
      ...books.map((b) => [
        b.id.toString(),
        b.title,
        b.author,
        b.wordCount?.toString() ?? '',
        b.pageCount?.toString() ?? '',
        b.rating?.toString() ?? '',
        b.isFinished.toString(),
        b.isFavorite.toString(),
        b.bookTypeId.toString(),
        b.dateAdded,
        b.dateStarted ?? '',
        b.dateFinished ?? '',
        b.isbn ?? '',
        b.userReview ?? '',
        b.durationMinutes?.toString() ?? '',
        b.shelfId.toString(),
        // Filename only — absolute paths are device-specific and would be
        // meaningless after a reinstall or on another device.
        b.coverPath == null ? '' : p.basename(b.coverPath!),
        b.openLibraryKey ?? '',
        // Appended last so older exports, which stop at open_library_key, still
        // line up column-for-column on import.
        b.coverShape.toString(),
        b.narrator ?? '',
        // By name, not id: series ids are local and get recreated on restore.
        b.seriesName ?? '',
        b.seriesPosition?.toString() ?? '',
        b.pricePaid?.toString() ?? '',
        b.datePurchased ?? '',
        b.openLibraryEditionKey ?? '',
        b.editionPublisher ?? '',
        b.editionYear?.toString() ?? '',
        b.firstPublished?.toString() ?? '',
        b.seriesTimeline?.toString() ?? '',
        b.description ?? '',
        b.language ?? '',
      ]),
    ];
  }

  List<List<String>> _sessionsCsvRows(List<Session> sessions) {
    return [
      [
        'session_id', 'book_id', 'pages_read', 'duration_minutes', 'date',
        'notes', 'start_page', 'end_page', 'start_position', 'end_position',
        // Last, so older versions — which read sessions by position — still
        // restore a newer backup.
        'read_id',
      ],
      ...sessions.map((s) => [
        s.id.toString(),
        s.bookId.toString(),
        s.pagesRead.toString(),
        s.durationMinutes.toString(),
        s.date.toString(),
        s.notes ?? '',
        s.startPage?.toString() ?? '',
        s.endPage?.toString() ?? '',
        s.startPosition?.toString() ?? '',
        s.endPosition?.toString() ?? '',
        s.readId?.toString() ?? '',
      ]),
    ];
  }

  /// Every read, as stored. Older versions ignore the file.
  List<List<String>> _readsCsvRows(List<Read> reads) {
    return [
      [
        'id', 'book_id', 'status', 'started_at', 'finished_at', 'rating',
        'review', 'created_at',
      ],
      for (final r in reads)
        [
          r.id.toString(),
          r.bookId.toString(),
          r.status.toString(),
          r.startedAt ?? '',
          r.finishedAt ?? '',
          r.rating?.toString() ?? '',
          r.review ?? '',
          r.createdAt,
        ],
    ];
  }

  List<Read> _parseReads(List<List<dynamic>> rows) => [
        for (final row in rows)
          if (row.length >= 8 &&
              int.tryParse(row[0].toString()) != null &&
              int.tryParse(row[1].toString()) != null)
            Read.fromMap({
              'id': row[0],
              'book_id': row[1],
              'status': row[2],
              'started_at': row[3],
              'finished_at': row[4],
              'rating': row[5],
              'review': row[6],
              'created_at': row[7],
            }),
      ];

  List<List<String>> _tagsCsvRows(List<Tag> tags) {
    return [
      ['id', 'name', 'color'],
      ...tags.map((t) => [
        t.id?.toString() ?? '',
        t.name,
        t.color.toString(),
      ]),
    ];
  }

  List<List<String>> _bookTagsCsvRows(List<BookTag> bookTags) {
    return [
      ['book_id', 'tag_id'],
      ...bookTags.map((bt) => [
        bt.bookId.toString(),
        bt.tagId.toString(),
      ]),
    ];
  }

  // Dates are written exactly as stored: effective_from is compared as a
  // yyyy-MM-dd string, so reformatting it would misplace every target.
  List<List<String>> _goalsCsvRows(List<Map<String, dynamic>> goals) {
    return [
      ['id', 'metric', 'period', 'target', 'created_at'],
      ...goals.map((g) => [
        g['id'].toString(),
        g['metric'].toString(),
        g['period'].toString(),
        g['target'].toString(),
        g['created_at'].toString(),
      ]),
    ];
  }

  List<List<String>> _goalTargetsCsvRows(List<Map<String, dynamic>> changes) {
    return [
      ['goal_id', 'target', 'effective_from'],
      ...changes.map((c) => [
        c['goal_id'].toString(),
        c['target'].toString(),
        c['effective_from'].toString(),
      ]),
    ];
  }

  /// Goals from a backup. Absent from backups made before goals were included,
  /// which then simply restore none.
  Future<int> _parseAndInsertGoals(
    List<List<dynamic>> goalRows,
    List<List<dynamic>> targetRows,
  ) async {
    final goals = <Map<String, dynamic>>[];
    for (final row in goalRows) {
      if (row.length < 5) continue;
      final id = int.tryParse(row[0].toString());
      final target = int.tryParse(row[3].toString());
      if (id == null || target == null) continue;
      goals.add({
        'id': id,
        'metric': row[1].toString(),
        'period': row[2].toString(),
        'target': target,
        'created_at': row[4].toString(),
      });
    }

    final changes = <Map<String, dynamic>>[];
    for (final row in targetRows) {
      if (row.length < 3) continue;
      final goalId = int.tryParse(row[0].toString());
      final target = int.tryParse(row[1].toString());
      if (goalId == null || target == null) continue;
      changes.add({
        'goal_id': goalId,
        'target': target,
        'effective_from': row[2].toString(),
      });
    }

    if (goals.isEmpty) return 0;
    return goalRepository.restoreBackupRows(goals, changes);
  }

  // ─── IMPORT ───────────────────────────────────────────────────────────────
  /// Deletes the copies the picker made of the files it handed over. It
  /// keeps every one, and a backup is tens of megabytes each time.
  void clearPickedFiles() {
    FilePicker.platform.clearTemporaryFiles().catchError((_) => false);
  }

  /// Asks for the file to import.
  ///
  /// A file chosen from a cloud folder is downloaded before the picker hands
  /// it over, which for a backup with its covers is a wait of its own — so
  /// [onProgress] hears about it as soon as the choice is made.
  Future<FilePickerResult?> _pickFile(ImportProgressCallback? onProgress) {
    return FilePicker.platform.pickFiles(
      type: FileType.any,
      onFileLoading: (status) {
        if (status == FilePickerStatus.picking) {
          onProgress?.call(const ImportProgress('Fetching file…'));
        }
      },
    );
  }

  /// Asks for a backup file and returns its path, or null if none was
  /// chosen. Restoring it is up to the caller, after showing what is in it;
  /// [clearPickedFiles] once done with it.
  Future<String?> pickBackupFile({ImportProgressCallback? onProgress}) async {
    final result = await _pickFile(onProgress);
    return result?.files.single.path;
  }

  /// Restore a backup zip produced by [exportBackup] straight away: cover
  /// images are copied back into the covers directory and every CSV is
  /// imported. Also accepts a legacy books CSV from the old CSV-only export.
  /// For onboarding, where there is no library yet to compare it with.
  ///
  /// [onProgress] hears nothing until a file is chosen, so a screen can wait
  /// for the first report before showing anything.
  Future<ImportExportResult> importBackup(
      {ImportProgressCallback? onProgress}) async {
    try {
      final path = await pickBackupFile(onProgress: onProgress);
      if (path == null) {
        return const ImportExportResult(success: false, message: 'Cancelled.');
      }
      if (isLegacyCsv(path)) {
        onProgress?.call(const ImportProgress('Importing…'));
        return await importLegacyCsvFile(path);
      }
      return await restoreBackupFile(path, onProgress: onProgress);
    } catch (e) {
      if (kDebugMode) print('Import error (backup): $e');
      return ImportExportResult(
          success: false, message: restoreErrorMessage(e));
    } finally {
      clearPickedFiles();
    }
  }

  /// A lone CSV from the old per-type export rather than a backup zip.
  static bool isLegacyCsv(String path) =>
      p.extension(path).toLowerCase() == '.csv';

  /// Imports a legacy CSV, identifying which table it holds from its header
  /// row (there were no images back then).
  Future<ImportExportResult> importLegacyCsvFile(String path) async {
    try {
      return await _importLegacyCsv(await File(path).readAsString());
    } catch (e) {
      if (kDebugMode) print('Import error (legacy CSV): $e');
      return ImportExportResult(success: false, message: 'Import failed: $e');
    }
  }

  /// What the backup at [path] holds, without restoring it: when it was
  /// made, and its books, sessions and covers. Throws
  /// [BackupFormatException] when it isn't a ReadStats backup.
  Future<BackupInfo> inspectBackup(String path) async {
    final summary = await _readBackupSummary(path);
    if (summary == null) throw const BackupFormatException();
    final named = summary.created == null ? _dateFromBackupName(path) : null;
    return BackupInfo(
      created: summary.created ?? named?.when,
      dayOnly: named?.dayOnly ?? false,
      books: summary.books,
      sessions: summary.sessions,
      covers: summary.covers,
      tags: summary.tags,
      goals: summary.goals,
      lastSession: summary.lastSession,
      sizeBytes: await File(path).length(),
    );
  }

  /// Why a restore failed, in words for the reader. Every failure leaves
  /// the library as it was, so each says so.
  static String restoreErrorMessage(Object error) {
    const unchanged = 'Your library wasn’t changed.';
    final reason = switch (error) {
      BackupFormatException(:final message) => message,
      FileSystemException(osError: OSError(errorCode: 28)) =>
        'There isn’t enough free space on this phone.',
      FileSystemException() => 'The backup file couldn’t be read.',
      ArchiveException() || FormatException() || RangeError() =>
        'This backup is damaged and can’t be restored.',
      _ => 'Something went wrong while restoring.',
    };
    return '$reason $unchanged';
  }

  // ─── RESTORE ──────────────────────────────────────────────────────────────

  /// Finishes off a restore the app closed during, at launch, before the
  /// database is opened. One that hadn't committed is undone — the library
  /// and its covers put back as they were; one that had only has its
  /// leftovers cleared.
  static Future<void> recoverInterruptedRestore() async {
    try {
      final undone = await BookRepository.rollBackUnfinishedReplace();
      final covers = await CoverService.coversDirectory();
      final (:staging, :previous) = _coverFolders(covers);
      if (await staging.exists()) await staging.delete(recursive: true);
      if (undone) {
        await _putBackCovers(previous, covers);
      } else if (await previous.exists()) {
        await previous.delete(recursive: true);
      }
    } catch (e) {
      if (kDebugMode) print('Restore recovery failed: $e');
    }
  }

  /// Restore the backup zip at [path] — one [exportBackup] made, or one
  /// downloaded from Google Drive. [source] is what analytics hears it came
  /// from.
  ///
  /// Checked first, then the covers unpacked beside the current ones, then
  /// the rows replaced. All or nothing: anything that fails leaves the
  /// library, covers included, as it was.
  Future<ImportExportResult> restoreBackupFile(
    String path, {
    ImportProgressCallback? onProgress,
    String source = 'backup',
  }) async {
    final coversDir = await CoverService.coversDirectory();
    final staging = _coverFolders(coversDir).staging;
    try {
      final clock = Stopwatch()..start();

      // Where each step sits in the whole, for the one bar the pill shows.
      // The covers are nearly all of the work.
      const spans = <RestoreStep, (double, double)>{
        RestoreStep.check: (0, 0.05),
        RestoreStep.covers: (0.05, 0.9),
        RestoreStep.library: (0.9, 1),
      };
      void report(RestoreStep step, String label,
          {double? done, String? detail}) {
        final (from, to) = spans[step]!;
        onProgress?.call(ImportProgress.step(
          label,
          step: step,
          fraction: from + (to - from) * (done ?? 0),
          stepFraction: done,
          detail: detail,
        ));
      }

      report(RestoreStep.check, 'Checking backup…');
      final info = await inspectBackup(path);

      // Unpacked beside the library's covers, not over them: they only
      // replace them once the rows are in.
      report(RestoreStep.covers, 'Restoring covers…');
      if (await staging.exists()) await staging.delete(recursive: true);
      final port = ReceivePort();
      port.listen((message) {
        final [done as int, total as int] = message as List;
        if (total == 0) return;
        report(RestoreStep.covers, 'Restoring covers · $done of $total',
            done: done / total, detail: '$done of $total');
      });
      final ({Map<String, String> csvs, int covers}) unpacked;
      try {
        unpacked = await _unpackBackup(path, staging.path, port.sendPort);
      } finally {
        port.close();
      }
      if (!unpacked.csvs.keys.any((k) => k.startsWith('books_data'))) {
        throw const BackupFormatException();
      }
      if (kDebugMode) {
        print('Restore: unpacked ${unpacked.covers} covers '
            '(${info.covers} listed) in ${clock.elapsedMilliseconds} ms');
      }

      List<List<dynamic>> csvRows(String prefix) {
        for (final entry in unpacked.csvs.entries) {
          if (entry.key.startsWith(prefix)) {
            final rows = const CsvToListConverter().convert(entry.value);
            return rows.length <= 1 ? const [] : rows.skip(1).toList();
          }
        }
        return const [];
      }

      // The rows, then the covers swapped in last of all. Until the
      // snapshot is deleted the restore can still be undone — by the catch
      // below, or at the next launch if the app closes partway.
      final snapshot = await bookRepository.snapshotLibrary();
      final ImportExportResult result;
      final Future<void> Function() finish;
      final Directory? previousCovers;
      try {
        await bookRepository.deleteAllBookRows();
        await tagRepository.deleteAllTags();
        await goalRepository.deleteAllGoals();
        (result, finish) = await _restoreRows(
          csvRows,
          (label, done) => report(RestoreStep.library, label, done: done),
          info.covers ?? unpacked.covers,
          clock,
          source,
        );
        final keep = <String>{
          for (final book in await bookRepository.getBooks())
            if (book.coverPath != null) p.basename(book.coverPath!),
        };
        previousCovers = await _swapInCovers(staging, coversDir, keep);
      } catch (e) {
        await bookRepository.rollBackLibrary(snapshot);
        // Whatever of the library's covers was set aside — the swap may
        // have stopped partway.
        await _putBackCovers(_coverFolders(coversDir).previous, coversDir);
        await snapshot.delete().catchError((_) => snapshot);
        rethrow;
      }

      // Done: from here a restart keeps the restored library, so nothing
      // after this can call the restore a failure.
      await snapshot.delete();
      try {
        await finish();
      } catch (e) {
        if (kDebugMode) print('Restore: finishing touches failed: $e');
      }
      final previous = previousCovers;
      if (previous != null) {
        await previous.delete(recursive: true).catchError((_) => previous);
      }

      // Covers written over ones already on screen have to be read again.
      PaintingBinding.instance.imageCache.clear();
      // A backup from before covers were JPEGs brings their PNGs back.
      unawaited(CoverService.compactStored());
      return result;
    } catch (e) {
      if (kDebugMode) print('Import error (backup): $e');
      return ImportExportResult(
          success: false, message: restoreErrorMessage(e));
    } finally {
      if (await staging.exists()) {
        await staging.delete(recursive: true).catchError((_) => staging);
      }
    }
  }

  /// Every table of a backup, into a library just emptied. Returns how it
  /// went, and what to do once the restore is done: the Recap picks and
  /// top books, kept outside the database, are only replaced then, so an
  /// undone restore leaves them as they were.
  Future<(ImportExportResult, Future<void> Function())> _restoreRows(
    List<List<dynamic>> Function(String prefix) csvRows,
    void Function(String label, double done) step,
    int coverCount,
    Stopwatch clock,
    String source,
  ) async {
    // Goals before books: screens reload their goals when the book list
    // changes, so they have to be in place by the time books land.
    step('Restoring goals…', 0);
    final goalsCount = await _parseAndInsertGoals(
      csvRows('goals_data'),
      csvRows('goal_target_changes_data'),
    );

    // Books and tags first — sessions and book_tags reference them by id.
    step('Restoring books…', 0.1);
    final booksCount = await _parseAndInsertBooks(csvRows('books_data'));
    final tagsCount = await _parseAndInsertTags(csvRows('tags_data'));
    step('Restoring sessions…', 0.5);
    final readLinks = <int, int>{};
    final sessionsCount = await _parseAndInsertSessions(
        csvRows('sessions_data'),
        readLinks: readLinks);
    // Reads as the backup has them, checked; a backup from before rereads
    // has its reads made from the book rows, as the upgrade did.
    final reads = _parseReads(csvRows('reads_data'));
    final rebuilt = reads.isEmpty
        ? await ReadRepository().deriveMissingReads(moveShelves: true)
        : await ReadRepository().restoreReads(reads, readLinks);
    if (kDebugMode) {
      print(reads.isEmpty
          ? 'Restore: reads made for $rebuilt books'
          : 'Restore: ${reads.length} reads, $rebuilt books rebuilt');
    }
    step('Finishing up…', 0.9);
    await _parseAndInsertBookTags(csvRows('book_tags_data'));
    // After books, so series are already there by name. Absent from
    // backups made before placeholders existed.
    await SeriesRepository().restorePlaceholders([
      for (final row in csvRows('series_placeholders_data'))
        if (row.length >= 2)
          {
            'series_name': row[0].toString(),
            'position': double.tryParse(row[1].toString()),
            'title': row.length > 2 ? row[2].toString() : null,
            'timeline':
                row.length > 3 ? double.tryParse(row[3].toString()) : null,
          },
    ]);
    // Absent from backups made before series had a reading order.
    await SeriesRepository().restoreReadingOrders([
      for (final row in csvRows('series_orders_data'))
        if (row.length >= 2)
          {
            'series_name': row[0].toString(),
            'reading_order': int.tryParse(row[1].toString()),
          },
    ]);
    // Book ids survive a restore, so the picks point at the same books.
    // Replaced even when the backup has none: whatever was chosen before
    // pointed at the books just replaced.
    final picks = <int, int>{
      for (final row in csvRows('wrapped_picks_data'))
        if (row.length >= 2)
          if ((int.tryParse(row[0].toString()), int.tryParse(row[1].toString()))
              case (final int year, final int id))
            year: id,
    };
    // The same, for the ranked lists: by book id, replaced even when the
    // backup has none. Rows come out in rank order.
    final topBooks = <String, List<int>>{};
    for (final row in csvRows('top_books_data')) {
      if (row.length < 3) continue;
      final id = int.tryParse(row[2].toString());
      if (id != null) topBooks.putIfAbsent(row[0].toString(), () => []).add(id);
    }
    Future<void> finish() async {
      await RecapStore.instance.replaceBookOfYearPicks(picks);
      await TopBooksStore.instance.replaceAll(topBooks);
    }

    if (kDebugMode) {
      print('Restore: done in ${clock.elapsedMilliseconds} ms');
    }
    AnalyticsService.instance.dataImported(source);
    // Rows a newer or damaged backup had that couldn't be read.
    final skipped = csvRows('books_data').length -
        booksCount +
        csvRows('sessions_data').length -
        sessionsCount;
    final result = ImportExportResult(
      success: true,
      message: 'Restored $booksCount books, $sessionsCount sessions, '
          '$tagsCount tags, $goalsCount goals, $coverCount covers.',
      summary: RestoreSummary(
        books: booksCount,
        sessions: sessionsCount,
        tags: tagsCount,
        goals: goalsCount,
        covers: coverCount,
        skipped: skipped,
      ),
    );
    return (result, finish);
  }

  /// Import a single CSV from the old per-type export, identifying the table
  /// by its header row.
  Future<ImportExportResult> _importLegacyCsv(String csvString) async {
    final rows = const CsvToListConverter().convert(csvString);
    if (rows.length <= 1) throw Exception('CSV has no data rows.');

    final header =
        rows.first.map((c) => c.toString().trim().toLowerCase()).toSet();
    final data = rows.skip(1).toList();

    final int count;
    final String type;
    if (header.contains('session_id')) {
      count = await _parseAndInsertSessions(data);
      await ReadRepository().deriveMissingReads(moveShelves: true);
      type = 'sessions';
    } else if (header.contains('title') && header.contains('author')) {
      count = await _parseAndInsertBooks(data);
      await ReadRepository().deriveMissingReads(moveShelves: true);
      type = 'books';
    } else if (header.contains('color')) {
      count = await _parseAndInsertTags(data);
      type = 'tags';
    } else if (header.contains('book_id') && header.contains('tag_id')) {
      count = await _parseAndInsertBookTags(data);
      type = 'book tags';
    } else {
      throw Exception('Unrecognized CSV format — expected a ReadStats export.');
    }

    return ImportExportResult(
      success: true,
      message: 'Imported $count $type.',
    );
  }

  Future<ImportExportResult> importGoodreadsCSV(
      {ImportProgressCallback? onProgress}) async {
    try {
      final result = await _pickFile(onProgress);
      if (result == null) {
        return const ImportExportResult(success: false, message: 'Cancelled.');
      }

      onProgress?.call(const ImportProgress('Importing books…'));
      final csvString = await File(result.files.single.path!).readAsString();
      final rows = _parseGoodreadsCSV(csvString);
      if (rows.length <= 1) throw Exception('CSV has no data rows.');

      final count = await _parseAndInsertGoodreadsBooks(rows);
      AnalyticsService.instance.dataImported('goodreads');
      return ImportExportResult(
        success: true,
        message: 'Imported $count books successfully.',
      );
    } catch (e) {
      if (kDebugMode) print('Import error (goodreads): $e');
      return ImportExportResult(success: false, message: 'Import failed: $e');
    } finally {
      clearPickedFiles();
    }
  }

  // ─── BOOKMORY IMPORT ───────────────────────────────────────────────────────

  /// Import books from a Bookmory export. Bookmory keeps its data in a
  /// sembast database, whose records are `{store, key, value}` with a JSON
  /// value. Three files carry it:
  /// - the `.db` export, or `new_bookmory.db` inside a backup zip: SQLite,
  ///   one record per row of its `entry` table;
  /// - `bookmory.db` inside older `.bookmory` zips (until late 2026, beside
  ///   `new_bookmory.db`): text, one JSON record per line.
  /// See `_parseAndInsertBookmory` for what is read from them. Cover images
  /// are best-effort: Bookmory stores only a URL, so each is re-downloaded.
  Future<ImportExportResult> importBookmory(
      {ImportProgressCallback? onProgress}) async {
    try {
      final result = await _pickFile(onProgress);
      if (result == null) {
        return const ImportExportResult(success: false, message: 'Cancelled.');
      }

      onProgress?.call(const ImportProgress('Reading export…'));
      final bytes = await File(result.files.single.path!).readAsBytes();
      final records = await _bookmoryRecords(bytes);
      if (records == null) {
        throw Exception(
            "Not a Bookmory export. In Bookmory, export your books in the "
            "Database (.db) format, or pick one of its backup files.");
      }

      final imported = await _parseAndInsertBookmory(records, onProgress);
      if (imported.success) AnalyticsService.instance.dataImported('bookmory');
      return imported;
    } catch (e) {
      if (kDebugMode) print('Import error (bookmory): $e');
      return ImportExportResult(success: false, message: 'Import failed: $e');
    } finally {
      clearPickedFiles();
    }
  }

  /// The live records of a Bookmory file — a SQLite `.db`, a zip holding
  /// one, or the older text database, bare or zipped — or null when [bytes]
  /// are none of those.
  Future<List<BookmoryRecord>?> _bookmoryRecords(Uint8List bytes) async {
    final isZip = bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B;
    if (!isZip) {
      return _isSqlite(bytes)
          ? _bookmorySqliteRecords(bytes)
          : _bookmoryTextRecords(utf8.decode(bytes, allowMalformed: true));
    }
    final files = {
      for (final f in ZipDecoder().decodeBytes(bytes).files)
        if (f.isFile)
          p.basename(f.name.replaceAll('\\', '/')): f.content as List<int>,
    };
    // Both are the same data where a zip has both; the SQLite one is what
    // Bookmory writes now.
    if (files['new_bookmory.db'] case final db? when _isSqlite(db)) {
      return _bookmorySqliteRecords(Uint8List.fromList(db));
    }
    if (files['bookmory.db'] case final text?) {
      return _bookmoryTextRecords(utf8.decode(text, allowMalformed: true));
    }
    return null;
  }

  static bool _isSqlite(List<int> bytes) =>
      bytes.length >= 16 &&
      String.fromCharCodes(bytes.sublist(0, 15)) == 'SQLite format 3';

  /// The rows of a SQLite Bookmory database's `entry` table, less deleted
  /// ones. sqflite only opens files, so [bytes] go through a temporary one.
  Future<List<BookmoryRecord>?> _bookmorySqliteRecords(Uint8List bytes) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path,
        'bookmory_import_${DateTime.now().microsecondsSinceEpoch}.db'));
    await file.writeAsBytes(bytes, flush: true);
    Database? db;
    try {
      db = await openDatabase(file.path, readOnly: true, singleInstance: false);
      final tables = await db.query('sqlite_master',
          where: "type = 'table' AND name = 'entry'");
      if (tables.isEmpty) return null;
      final rows = await db.query('entry',
          columns: ['store', 'key', 'value', 'deleted']);
      return [
        for (final row in rows)
          if (row['deleted'] != 1)
            if (_decodeBookmoryValue(row['value']) case final value?)
              (
                store: row['store'].toString(),
                key: row['key'].toString(),
                value: value,
              ),
      ];
    } finally {
      await db?.close();
      if (await file.exists()) await file.delete();
    }
  }

  /// The records of the older text database: a meta line, then one JSON
  /// record per line, where a later line for the same record replaces it
  /// and `"deleted": true` removes it.
  List<BookmoryRecord>? _bookmoryTextRecords(String text) {
    final byId = <(String, String), BookmoryRecord>{};
    var sawMeta = false;
    for (final raw in const LineSplitter().convert(text)) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final Object? decoded;
      try {
        decoded = jsonDecode(line);
      } catch (_) {
        continue; // a malformed line
      }
      if (decoded is! Map) continue;
      if (decoded['sembast'] != null) sawMeta = true;
      final store = decoded['store'];
      if (store == null) continue;
      final id = (store.toString(), decoded['key'].toString());
      final value = decoded['value'];
      if (decoded['deleted'] == true || value is! Map) {
        byId.remove(id);
      } else {
        byId[id] = (
          store: id.$1,
          key: id.$2,
          value: Map<String, dynamic>.from(value),
        );
      }
    }
    return sawMeta || byId.isNotEmpty ? byId.values.toList() : null;
  }

  static Map<String, dynamic>? _decodeBookmoryValue(Object? value) {
    if (value == null) return null;
    try {
      final decoded = jsonDecode(value.toString());
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }


  String? _nullableString(dynamic value) {
    if (value == null) return null;
    final s = value.toString().trim();
    return (s.isEmpty || s == 'null') ? null : s;
  }

  Future<int> _parseAndInsertBooks(List<List<dynamic>> rows) async {
    final books = <Book>[];
    for (final row in rows) {
      if (row.length < 12) continue;
      try {
        // Legacy exports include is_complete at index 6. Use it only to
        // backfill date_finished when importing old CSVs that predate the
        // date_finished field.
        final wasComplete = row[6] == 1 || row[6].toString().toLowerCase() == 'true';
        final dateAdded = DateUtils.parseAndFormatDate(row[9].toString());
        final dateFinished = row[11]?.toString().isNotEmpty == true
            ? DateUtils.parseAndFormatOptionalDate(row[11].toString())
            : (wasComplete ? dateAdded : null);

        books.add(Book(
          id: row[0] ?? 0,
          title: row[1].toString(),
          author: row[2].toString(),
          wordCount: int.tryParse(row[3].toString()),
          pageCount: int.tryParse(row[4].toString()),
          rating: double.tryParse(row[5].toString()),
          isFavorite: row[7] == 1 || row[7].toString().toLowerCase() == 'true',
          bookTypeId: int.tryParse(row[8].toString()) ?? 0,
          dateAdded: dateAdded,
          dateStarted: row[10]?.toString().isNotEmpty == true
              ? DateUtils.parseAndFormatOptionalDate(row[10].toString())
              : null,
          dateFinished: dateFinished,
          isbn: row.length > 12 ? _nullableString(row[12]) : null,
          userReview: row.length > 13 ? _nullableString(row[13]) : null,
          durationMinutes: row.length > 14
              ? int.tryParse(row[14].toString())
              : null,
          shelfId: row.length > 15
              ? int.tryParse(row[15].toString()) ?? Shelf.wantToRead
              : Shelf.wantToRead,
          // Older exports stored absolute paths; keep only the filename so it
          // resolves against this device's covers directory.
          coverPath: row.length > 16 && _nullableString(row[16]) != null
              ? p.basename(_nullableString(row[16])!)
              : null,
          openLibraryKey: row.length > 17 ? _nullableString(row[17]) : null,
          // Absent from exports made before cover shapes existed — those covers
          // were all cropped 2:3, which is what portrait means.
          coverShape: row.length > 18
              ? int.tryParse(row[18].toString()) ??
                  CoverShape.portrait
              : CoverShape.portrait,
          narrator: row.length > 19 ? _nullableString(row[19]) : null,
          seriesName: row.length > 20 ? _nullableString(row[20]) : null,
          seriesPosition:
              row.length > 21 ? double.tryParse(row[21].toString()) : null,
          // Absent from backups made before prices were kept.
          pricePaid:
              row.length > 22 ? double.tryParse(row[22].toString()) : null,
          datePurchased: row.length > 23 ? _nullableString(row[23]) : null,
          // Absent from backups made before editions were kept.
          openLibraryEditionKey:
              row.length > 24 ? _nullableString(row[24]) : null,
          editionPublisher: row.length > 25 ? _nullableString(row[25]) : null,
          editionYear:
              row.length > 26 ? int.tryParse(row[26].toString()) : null,
          // Absent from backups made before series had two orders.
          firstPublished:
              row.length > 27 ? int.tryParse(row[27].toString()) : null,
          seriesTimeline:
              row.length > 28 ? double.tryParse(row[28].toString()) : null,
          // Absent from backups made before descriptions and languages.
          description: row.length > 29 ? _nullableString(row[29]) : null,
          language: row.length > 30 ? _nullableString(row[30]) : null,
        ));
      } catch (e) {
        if (kDebugMode) print('Skipping book row: $e');
      }
    }
    await SeriesRepository().resolveNames(books);
    // Reads come after the sessions are in, so each lands in its read.
    if (books.isNotEmpty) {
      await bookRepository.addBooksBatch(books, deriveReads: false);
    }
    return books.length;
  }

  /// Inserts the sessions in [rows] without their reads, which aren't in
  /// yet; the read each was in goes into [readLinks], by session id, for
  /// `restoreReads` to put back.
  Future<int> _parseAndInsertSessions(List<List<dynamic>> rows,
      {Map<int, int>? readLinks}) async {
    final sessions = <Session>[];
    for (final row in rows) {
      if (row.length < 5) continue;
      try {
        final id = int.tryParse(row[0].toString()) ?? 0;
        // Absent from backups made before rereads; their reads are made
        // after.
        final readId =
            row.length > 10 ? int.tryParse(row[10].toString()) : null;
        if (readId != null && id != 0) readLinks?[id] = readId;
        sessions.add(Session(
          id: id,
          bookId: int.tryParse(row[1].toString()) ?? 0,
          pagesRead: int.tryParse(row[2].toString()) ?? 0,
          durationMinutes: int.tryParse(row[3].toString()) ?? 0,
          date: DateUtils.parseAndFormatDate(row[4].toString()),
          notes: row.length > 5 ? _nullableString(row[5]) : null,
          // Absent from backups made before page numbers were kept.
          startPage: row.length > 6 ? int.tryParse(row[6].toString()) : null,
          endPage: row.length > 7 ? int.tryParse(row[7].toString()) : null,
          // And from ones made before audiobook positions were.
          startPosition:
              row.length > 8 ? int.tryParse(row[8].toString()) : null,
          endPosition: row.length > 9 ? int.tryParse(row[9].toString()) : null,
        ));
      } catch (e) {
        if (kDebugMode) print('Skipping session row: $e');
      }
    }
    if (sessions.isNotEmpty) await sessionRepository.addSessionsBatch(sessions);
    return sessions.length;
  }

  Future<int> _parseAndInsertTags(List<List<dynamic>> rows) async {
    final tags = <Tag>[];
    for (final row in rows) {
      if (row.length < 3) continue;
      try {
        tags.add(Tag(
          id: int.tryParse(row[0].toString()),
          name: row[1].toString(),
          color: int.tryParse(row[2].toString()) ?? 0,
        ));
      } catch (e) {
        if (kDebugMode) print('Skipping tag row: $e');
      }
    }
    if (tags.isNotEmpty) await tagRepository.addTagsBatch(tags);
    return tags.length;
  }

  Future<int> _parseAndInsertBookTags(List<List<dynamic>> rows) async {
    final bookTags = <BookTag>[];
    for (final row in rows) {
      if (row.length < 2) continue;
      try {
        bookTags.add(BookTag(
          bookId: int.tryParse(row[0].toString()) ?? 0,
          tagId: int.tryParse(row[1].toString()) ?? 0,
        ));
      } catch (e) {
        if (kDebugMode) print('Skipping book_tag row: $e');
      }
    }
    if (bookTags.isNotEmpty) await tagRepository.addBookTagsBatch(bookTags);
    return bookTags.length;
  }


}
