import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/session.dart';
import 'package:read_stats/data/models/tag.dart';
import 'package:read_stats/data/repositories/planner_repository.dart';
import 'package:read_stats/data/repositories/series_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/data/services/recap_store.dart';
import 'package:read_stats/data/services/top_books_store.dart';

import '../../helpers/backup.dart';
import '../../helpers/db_dump.dart';
import '../../helpers/test_env.dart';

void main() {
  useTestEnv();

  // The stores outlive a test; its preferences don't.
  setUp(() async {
    await RecapStore.instance.load();
    await TopBooksStore.instance.load();
  });

  test('a backup brings the whole library back', () async {
    final service = backupService();
    expect((await service.loadDemoData()).success, isTrue);
    // The demo has something in every other part of a backup.
    final lastYear = DateTime.now().year - 1;
    await TopBooksStore.instance.setBookOfYear(lastYear, 3);
    final series = await SeriesRepository().readingOrderRows();
    final db = await DatabaseHelper().database;
    if (series.isEmpty) await db.update('series', {'reading_order': 1});
    // A cover with the uncropped original kept beside it.
    final covers = (await CoverService.coversDirectory()).path;
    final cover = Directory(covers).listSync().first.path;
    await File(p.join(covers,
            '${p.basenameWithoutExtension(cover)}_original.jpg'))
        .writeAsBytes([0xFF, 0xD8, 1, 2, 3]);
    // Up Next out of the order its books were added in.
    final upNext = await PlannerRepository().getPlannerBooks();
    await PlannerRepository().reorderBooks(upNext.reversed.toList());

    final before = await dumpEverything();
    for (final MapEntry(:key, :value) in before.entries) {
      expect(value, isNotEmpty, reason: 'nothing in $key to bring back');
    }
    final backup = await makeBackup();
    expect((await service.deleteAllData()).success, isTrue);

    final result = await service.restoreBackupFile(backup);
    expect(result.success, isTrue, reason: result.message);
    expect(result.summary!.skipped, 0);
    final after = await dumpEverything();
    // Recently Deleted stays out of backups on purpose.
    expect(after['deleted_books'], isEmpty);
    final (was, now) = (_byName(before), _byName(after));
    for (final part in was.keys) {
      expect(now[part], was[part], reason: part);
    }
  });

  test('text comes back as it was typed', () async {
    // Digits typed as text, an ISBN-10 above all, are not numbers.
    const typed = {
      'title': '1984',
      'author': 'Brian "Flann" O\'Brien, Jr.',
      'isbn': '0306406152',
      'user_review': 'First line\nSecond, with a comma\n\nCafé 📚',
      'description': '007',
      'notes': '0042',
      'tag': '1.50',
    };
    final id = await DatabaseHelper().insertBook({
      for (final key in ['title', 'author', 'isbn', 'user_review', 'description'])
        key: typed[key],
    });
    await SessionRepository().addSessionsBatch([
      Session(
        bookId: id,
        pagesRead: 12,
        durationMinutes: 30,
        date: '2026-01-03T20:15:00.000',
        notes: typed['notes'],
      ),
    ]);
    await TagRepository().createTag(Tag(name: typed['tag']!, color: 5));

    final backup = await makeBackup();
    await backupService().deleteAllData();
    expect((await backupService().restoreBackupFile(backup)).success, isTrue);
    final after = await dumpLibrary();
    final book = after['books']!.single;
    expect({
      for (final key in ['title', 'author', 'isbn', 'user_review', 'description'])
        key: book[key],
      'notes': after['sessions']!.single['notes'],
      'tag': after['tags']!.single['name'],
    }, typed);
  });

  test('a backup from before Up Next was kept restores with it empty',
      () async {
    final id = await DatabaseHelper().insertBook({'title': 'Emma'});
    await PlannerRepository().addBookById(id);
    final contents = await backupService().backupCsvs();
    final (:path, covers: _) = await backupService().packBackupZip(
      {...contents.csvs}..remove('planner_data.csv'),
      fileName: 'old.zip',
      books: contents.books,
      sessions: contents.sessions,
    );

    expect((await backupService().restoreBackupFile(path)).success, isTrue);
    final after = await dumpEverything();
    expect(after['books'], hasLength(1));
    expect(after['planner_books'], isEmpty);
  });
}

/// [dump] without what a restore may change: series, planned books, goals and
/// Up Next rows get new ids, so they go by name instead, and a session's
/// missing minutes or pages come back as 0.
Map<String, Object?> _byName(Map<String, Object?> dump) {
  List<Map<String, Object?>> rows(String table) =>
      dump[table]! as List<Map<String, Object?>>;
  final series = {for (final s in rows('series')) s['id']: s['name']};
  final goals = {
    for (final g in rows('goals')) g['id']: '${g['metric']} ${g['period']}',
  };
  List<Map<String, Object?>> sorted(Iterable<Map<String, Object?>> rows) =>
      rows.toList()..sort((a, b) => '$a'.compareTo('$b'));

  return {
    ...dump,
    'books': [
      for (final b in rows('books')) {...b, 'series_id': series[b['series_id']]},
    ],
    'sessions': [
      for (final s in rows('sessions'))
        {
          ...s,
          'pages_read': s['pages_read'] ?? 0,
          'duration_minutes': s['duration_minutes'] ?? 0,
        },
    ],
    'series': sorted([for (final s in rows('series')) {...s}..remove('id')]),
    'series_placeholders': sorted([
      for (final s in rows('series_placeholders'))
        {...s, 'series_id': series[s['series_id']]}..remove('id'),
    ]),
    'goals': sorted([for (final g in rows('goals')) {...g}..remove('id')]),
    'goal_target_changes': sorted([
      for (final c in rows('goal_target_changes'))
        {...c, 'goal_id': goals[c['goal_id']]}..remove('id'),
    ]),
    'planner_books': [
      for (final b in rows('planner_books').toList()
        ..sort((a, b) =>
            (a['sort_order']! as int).compareTo(b['sort_order']! as int)))
        (b['book_id'], b['date_added']),
    ],
  }..remove('deleted_books');
}
