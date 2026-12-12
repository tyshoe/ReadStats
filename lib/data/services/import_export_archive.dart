part of 'import_export_service.dart';

/// The steps of a restore, in order, for a screen that lists them.
enum RestoreStep {
  /// The backup arriving from Google Drive or a folder.
  download,

  /// Making sure the file is a ReadStats backup before anything changes.
  check,

  /// The backup's covers, unpacked beside the current ones.
  covers,

  /// The books, sessions and the rest replacing the library's.
  library,
}

/// The steps of making a backup, in order, for a screen that lists them.
enum BackupStep {
  /// Every table read, at one moment.
  read,

  /// The covers packed with them into one file.
  pack,

  /// That file opened again, to be sure it holds what went in.
  check,

  /// Uploaded, saved to the folder, or handed to the share sheet.
  save,

  /// Backups past the ones kept, removed.
  tidy,
}

/// How far a backup has got: its step, how far along that step is (0 to 1,
/// or null when it can't be counted) and its count in words ("12 of 69",
/// "3.1 of 8.6 MB").
@immutable
class BackupProgress {
  final BackupStep step;
  final double? fraction;
  final String? detail;

  const BackupProgress(this.step, {this.fraction, this.detail});

  /// One line for the progress pill.
  String get label {
    final what = switch (step) {
      BackupStep.read => 'Reading your library',
      BackupStep.pack => 'Packing covers',
      BackupStep.check => 'Checking the backup',
      BackupStep.save => 'Saving',
      BackupStep.tidy => 'Clearing out old backups',
    };
    return detail == null ? '$what…' : '$what · $detail';
  }
}

typedef BackupProgressCallback = void Function(BackupProgress progress);

/// A backup's tables as CSV text by filename, with what they hold: the
/// counts shown beside each backup, and checked once it's packed.
typedef BackupContents = ({
  Map<String, String> csvs,
  int books,
  int sessions,
  int tags,
  int goals,
  DateTime? lastSession,
});

/// What a backup holds, read without restoring it. A field is null when the
/// backup can't say: a list of backups knows its books and sessions but not
/// its covers, and a backup from before backups described themselves knows
/// no date.
@immutable
class BackupInfo {
  final DateTime? created;

  /// [created] came from a file name with a day but no time.
  final bool dayOnly;
  final int? books;
  final int? sessions;

  /// Books' covers, not counting the uncropped originals kept beside some.
  final int? covers;
  final int? tags;
  final int? goals;

  /// The newest session's date: how recent the reading in it is.
  final DateTime? lastSession;
  final int? sizeBytes;

  const BackupInfo({
    this.created,
    this.dayOnly = false,
    this.books,
    this.sessions,
    this.covers,
    this.tags,
    this.goals,
    this.lastSession,
    this.sizeBytes,
  });

  /// This, with what [other] knows that this doesn't.
  BackupInfo filledFrom(BackupInfo other) => BackupInfo(
        created: created ?? other.created,
        dayOnly: created != null ? dayOnly : other.dayOnly,
        books: books ?? other.books,
        sessions: sessions ?? other.sessions,
        covers: covers ?? other.covers,
        tags: tags ?? other.tags,
        goals: goals ?? other.goals,
        lastSession: lastSession ?? other.lastSession,
        sizeBytes: sizeBytes ?? other.sizeBytes,
      );
}

/// What a restore brought back, for the screen that shows how it ended.
@immutable
class RestoreSummary {
  final int books;
  final int sessions;
  final int tags;
  final int goals;
  final int covers;

  /// Rows in the backup that couldn't be read, and so were left out.
  final int skipped;

  const RestoreSummary({
    required this.books,
    required this.sessions,
    required this.tags,
    required this.goals,
    required this.covers,
    required this.skipped,
  });
}

/// A file that isn't a ReadStats backup, or is damaged. Thrown before
/// anything in the library changes.
class BackupFormatException implements Exception {
  final String message;
  const BackupFormatException(
      [this.message = 'This file isn’t a ReadStats backup.']);

  @override
  String toString() => message;
}

/// Written into every backup: when it was made and what it holds, so a
/// restore can say so before replacing anything. Older versions ignore it.
const _backupInfoName = 'backup_info.json';

/// Unpacks a backup zip off the UI thread: writes every cover into
/// [coversPath] and hands back the text of each CSV by filename.
///
/// The zip is read as it goes rather than loaded whole, and the covers are
/// most of it — inflating them where the app draws froze it for the length
/// of the restore. [progress] is sent `[done, total]` as each cover lands.
///
/// Top-level so the isolate's closure can only capture what is passed in.
Future<({Map<String, String> csvs, int covers})> _unpackBackup(
    String zipPath, String coversPath, SendPort progress) {
  return Isolate.run(() {
    final input = InputFileStream(zipPath);
    try {
      final archive = ZipDecoder().decodeBuffer(input);
      final csvs = <String, String>{};
      final covers = <(String, ArchiveFile)>[];
      for (final file in archive.files) {
        if (!file.isFile) continue;
        final name = file.name.replaceAll('\\', '/');
        final base = p.basename(name);
        if (base.isEmpty) continue;
        if (name.startsWith('covers/')) {
          covers.add((base, file));
        } else if (base.endsWith('.csv')) {
          csvs[base] = utf8.decode(file.content as List<int>);
          file.clear();
        }
      }

      Directory(coversPath).createSync(recursive: true);
      progress.send([0, covers.length]);
      for (var i = 0; i < covers.length; i++) {
        final (base, file) = covers[i];
        File(p.join(coversPath, base))
            .writeAsBytesSync(file.content as List<int>);
        file.clear();
        progress.send([i + 1, covers.length]);
      }
      return (csvs: csvs, covers: covers.length);
    } finally {
      input.closeSync();
    }
  });
}

/// Packs a backup zip off the UI thread: a [_backupInfoName] saying when it
/// was made and what it holds, [csvs] by filename, then every file in
/// [coversPath], written straight to [zipPath]. Returns how many covers went
/// in.
///
/// The covers are read and written one at a time, so the backup is never
/// held whole in memory, and stored rather than deflated — a cover is
/// already compressed, and squeezing it again only cost time. [progress] is
/// sent `[done, total]` as each one is packed.
///
/// Top-level so the isolate's closure can only capture what is passed in.
Future<int> _packBackup(
  String zipPath,
  Map<String, String> csvs,
  String coversPath,
  ({int books, int sessions}) counts,
  SendPort progress,
) {
  final created = DateTime.now().toIso8601String();
  return Isolate.run(() {
    final output = OutputFileStream(zipPath);
    try {
      final dir = Directory(coversPath);
      final covers = dir.existsSync()
          ? dir.listSync().whereType<File>().toList()
          : const <File>[];

      final encoder = ZipEncoder()..startEncode(output);
      void addText(String name, String text) {
        final bytes = utf8.encode(text);
        encoder.addFile(ArchiveFile(name, bytes.length, bytes));
      }

      addText(
        _backupInfoName,
        jsonEncode({
          'format': 1,
          'created': created,
          'books': counts.books,
          'sessions': counts.sessions,
          'covers': covers.length,
        }),
      );
      csvs.forEach(addText);

      progress.send([0, covers.length]);
      for (var i = 0; i < covers.length; i++) {
        final bytes = covers[i].readAsBytesSync();
        encoder.addFile(ArchiveFile.noCompress(
            'covers/${p.basename(covers[i].path)}', bytes.length, bytes));
        progress.send([i + 1, covers.length]);
      }
      encoder.endEncode();
      return covers.length;
    } finally {
      output.closeSync();
    }
  });
}

/// What [_readBackupSummary] finds in a backup.
typedef _BackupSummary = ({
  DateTime? created,
  int books,
  int sessions,
  int tags,
  int goals,
  DateTime? lastSession,
  int files,
  int covers,
});

/// Reads what the backup zip at [zipPath] holds without unpacking its
/// covers, off the UI thread. Null when it isn't a ReadStats backup: not a
/// zip, or one without the books table every backup has.
///
/// `files` is every image in it; `covers` leaves out the uncropped
/// originals kept beside some, so it can be set beside a library's count.
Future<_BackupSummary?> _readBackupSummary(String zipPath) {
  return Isolate.run(() {
    InputFileStream? input;
    try {
      input = InputFileStream(zipPath);
      final archive = ZipDecoder().decodeBuffer(input);
      final tables = <String, String>{};
      String? info;
      var files = 0, covers = 0;
      for (final file in archive.files) {
        if (!file.isFile) continue;
        final name = file.name.replaceAll('\\', '/');
        final base = p.basename(name);
        if (name.startsWith('covers/')) {
          files++;
          if (!base.contains('_original.')) covers++;
        } else if (base == _backupInfoName) {
          info = utf8.decode(file.content as List<int>);
        } else if (base.endsWith('.csv')) {
          for (final table in const [
            'books_data',
            'sessions_data',
            'tags_data',
            'goals_data',
          ]) {
            if (base.startsWith(table)) {
              tables[table] = utf8.decode(file.content as List<int>);
            }
          }
        }
      }
      if (tables['books_data'] == null) return null;

      List<List<dynamic>> rows(String table) {
        final csv = tables[table];
        if (csv == null) return const [];
        final all = const CsvToListConverter().convert(csv);
        return all.length <= 1 ? const [] : all.sublist(1);
      }

      final sessions = rows('sessions_data');
      DateTime? lastSession;
      for (final row in sessions) {
        if (row.length < 5) continue;
        final date = DateTime.tryParse('${row[4]}');
        if (date != null && (lastSession == null || date.isAfter(lastSession))) {
          lastSession = date;
        }
      }
      DateTime? created;
      if (info != null) {
        final json = jsonDecode(info);
        if (json is Map) created = DateTime.tryParse('${json['created']}');
      }
      return (
        created: created,
        books: rows('books_data').length,
        sessions: sessions.length,
        tags: rows('tags_data').length,
        goals: rows('goals_data').length,
        lastSession: lastSession,
        files: files,
        covers: covers,
      );
    } on Exception {
      // Not a zip, or a damaged one.
      return null;
    } finally {
      input?.closeSync();
    }
  });
}

/// When a backup was made, from its file name — for backups from before
/// they said so themselves. Names look like `readstats_backup_20261211_211300`,
/// `ReadStats Backup 2026-11-22` or `ReadStats Backup 2026-11-21 18-04`.
({DateTime when, bool dayOnly})? _dateFromBackupName(String path) {
  final match = RegExp(r'(\d{4})-?(\d{2})-?(\d{2})(?:[ _](\d{2})-?(\d{2}))?')
      .firstMatch(p.basenameWithoutExtension(path));
  if (match == null) return null;
  int part(int i) => int.parse(match.group(i)!);
  final hasTime = match.group(4) != null;
  final when = DateTime(part(1), part(2), part(3), hasTime ? part(4) : 0,
      hasTime ? part(5) : 0);
  if (when.month != part(2) || when.year < 2000) return null;
  return (when: when, dayOnly: !hasTime);
}

/// The covers folder's working copies during a restore: the backup's covers
/// are unpacked into [staging], and the library's own wait in [previous]
/// until the new ones are in place.
({Directory staging, Directory previous}) _coverFolders(Directory covers) => (
      staging: Directory('${covers.path}_restore'),
      previous: Directory('${covers.path}_previous'),
    );

/// Puts the covers unpacked into [staging] in place of [covers], once the
/// rest of the restore has landed. The library's own covers are moved aside,
/// not deleted: they are returned for [_putBackCovers] should the restore
/// still be undone, and deleted once it is done. Null when there were none.
///
/// Of the library's own covers, only those named by a restored book and
/// missing from the backup are kept (a backup from before covers were
/// included) — copied, so the set put aside stays whole. The rest belonged to
/// books that are gone.
Future<Directory?> _swapInCovers(
    Directory staging, Directory covers, Set<String> keep) async {
  final previous = _coverFolders(covers).previous;
  if (await previous.exists()) await previous.delete(recursive: true);
  if (!await staging.exists()) await staging.create(recursive: true);
  final hadCovers = await covers.exists();
  if (hadCovers) await covers.rename(previous.path);
  try {
    await staging.rename(covers.path);
  } catch (_) {
    if (hadCovers) await previous.rename(covers.path);
    rethrow;
  }
  if (!hadCovers) return null;
  for (final name in keep) {
    if (await File(p.join(covers.path, name)).exists()) continue;
    // With its original, if it had one, so it can still be re-cropped.
    for (final kept in [name, name.replaceFirst('.jpg', '_original.jpg')]) {
      final source = File(p.join(previous.path, kept));
      if (await source.exists()) {
        await source.copy(p.join(covers.path, kept));
      }
    }
  }
  return previous;
}

/// Undoes [_swapInCovers]: the covers set aside in [previous] go back in
/// place of [covers].
Future<void> _putBackCovers(Directory previous, Directory covers) async {
  if (!await previous.exists()) return;
  if (await covers.exists()) await covers.delete(recursive: true);
  await previous.rename(covers.path);
}
