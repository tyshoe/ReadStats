import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:sqflite/sqflite.dart';

import '../../helpers/db_dump.dart';
import '../../helpers/db_schema.dart';
import '../../helpers/test_env.dart';

/// The databases in test/fixtures/db were each made by that version of the
/// app, holding the same small library as far as the version could.
const _versions = {6: 'v06', 8: 'v08', 15: 'v15', 17: 'v17'};

/// Each book's reads after an upgrade: status, start, finish, rating and the
/// days of its sessions.
const _reads = <String, List<(int, String?, String?, double?, String)>>{
  'The Time Machine': [
    (ReadStatus.reading, '2026-07-01', null, null, '07-01 07-02'),
  ],
  'Middlemarch': [],
  'Emma': [
    (ReadStatus.finished, '2026-02-01', '2026-02-20', 4.5, '02-01 02-20'),
  ],
  'Moby-Dick': [
    (ReadStatus.abandoned, '2026-03-01', '2026-03-09', 2.0, '03-05'),
  ],
  // Started after it was finished: kept as the reader had it.
  'A Study in Scarlet': [
    (ReadStatus.finished, '2026-05-20', '2026-05-02', 4.0, '05-10'),
  ],
  // On Reading with a finish date: being read again.
  'The Sign of the Four': [
    (ReadStatus.finished, '2026-04-01', '2026-04-10', 5.0, '04-01'),
    (ReadStatus.reading, '2026-06-05', null, null, '06-05'),
  ],
  // On the reader's own shelf with a finish date.
  'Persuasion': [
    (ReadStatus.finished, null, '2026-06-15', null, ''),
  ],
};

void main() {
  useTestEnv();

  /// Puts a version's library where the app looks for its own, and returns
  /// its rows as they are before the app opens it.
  Future<Map<String, List<Map<String, Object?>>>> install(String fixture) async {
    final path = '${testDir.path}/books.db';
    await File('test/fixtures/db/$fixture.db').copy(path);
    final db = await openDatabase(path, singleInstance: false);
    final rows = await dumpLibrary(of: db);
    await db.close();
    return rows;
  }

  for (final MapEntry(key: version, value: fixture) in _versions.entries) {
    group('upgrading from version $version', () {
      test('gives the same tables as a new library', () async {
        await install(fixture);
        final db = await DatabaseHelper().database;
        expect(await db.getVersion(), 21);
        expect(
          await describeSchema(db),
          File('test/fixtures/schema/v21.txt')
              .readAsStringSync()
              .replaceAll('\r\n', '\n'),
        );
        expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      });

      test('keeps every row and value', () async {
        final before = await install(fixture);
        final after = await dumpLibrary();

        // The two changes the upgrade makes on purpose: a book being read
        // again shows when that began, and one with a finish date on a shelf
        // of the reader's own moves to Finished.
        final expected = {
          for (final MapEntry(key: table, value: rows) in before.entries)
            table: [
              for (final row in rows)
                {
                  ...row,
                  if (row['title'] == 'The Sign of the Four')
                    'date_started': '2026-06-05T00:00:00.000',
                  if (row['title'] == 'Persuasion') 'shelf_id': Shelf.finished,
                },
            ],
        };
        expect({
          for (final MapEntry(key: table, value: rows) in expected.entries)
            table: [
              for (final row in after[table]!)
                {
                  for (final column in row.keys)
                    if (rows.isEmpty || rows.first.containsKey(column))
                      column: row[column],
                },
            ],
        }, expected);
        // Guards the comparison itself: these must have had rows to keep.
        for (final table in [
          'books', 'sessions', 'tags', 'book_tags', 'goals', //
          'goal_target_changes', 'planner_books', 'shelves',
          if (version >= 9) ...['series', 'series_placeholders'],
        ]) {
          expect(before[table], isNotEmpty, reason: table);
        }
      });

      test('makes the right reads, each with its own sessions', () async {
        await install(fixture);
        final after = await dumpLibrary();
        final sessions = after['sessions']!;
        final reads = after['reads']!.map(Read.fromMap).toList();

        String? day(String? date) => date?.substring(0, 10);
        expect({
          for (final book in after['books']!)
            book['title']: [
              for (final r in ReadHistory.ordered(
                  reads.where((r) => r.bookId == book['id'])))
                (
                  r.status,
                  day(r.startedAt),
                  day(r.finishedAt),
                  r.rating,
                  [
                    for (final s in sessions)
                      if (s['read_id'] == r.id)
                        (s['date']! as String).substring(5, 10),
                  ].join(' '),
                ),
            ],
        }, _reads);

        for (final book in after['books']!) {
          final problems = ReadIntegrity.check(
            book,
            [
              for (final r in reads)
                if (r.bookId == book['id']) r,
            ],
            [
              for (final s in sessions)
                if (s['book_id'] == book['id'])
                  (id: s['id']! as int, readId: s['read_id'] as int?),
            ],
          );
          expect(problems, isEmpty);
        }
      });

      test('happens once: opening it again changes nothing', () async {
        await install(fixture);
        final first = await dumpLibrary();
        await DatabaseHelper.resetForTest();
        expect(await dumpLibrary(), first);
      });
    });
  }
}
