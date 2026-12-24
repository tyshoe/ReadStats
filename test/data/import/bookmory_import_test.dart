import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:sqflite/sqflite.dart';

import '../../helpers/backup.dart';
import '../../helpers/db_dump.dart';
import '../../helpers/integrity.dart';
import '../../helpers/plugins.dart';
import '../../helpers/test_env.dart';

int _ms(int year, int month, int day, [int hour = 0]) =>
    DateTime(year, month, day, hour).millisecondsSinceEpoch;

/// Bookmory's "not yet".
const _never = 8640000000000000;

/// A sitting of [minutes] that ended on [page], as Bookmory keeps the two.
Map<String, Object?> _sitting(int at, int minutes) =>
    {'read_started_at': at, 'created_at': at, 'elapsed_sec': minutes * 60};
Map<String, Object?> _page(int at, int page) =>
    {'created_at': at, 'page': page, 'page_type': 'PAGE'};

final _records = [
  (store: 'series', key: 's1', deleted: false, value: {'name': 'Highbury'}),
  (store: 'collections', key: 'c1', deleted: false, value: {'name': 'Favorite'}),
  (
    store: 'books',
    key: 'b1',
    deleted: false,
    value: {
      'title': 'Emma',
      'authors': ['Jane Austen'],
      'isbn': '978-0-00-000001-9',
      'book_type': 'hardcover',
      'total_page': 474,
      'created_at': _ms(2025, 1, 1),
      'first_read_start_date': _ms(2025, 3, 1),
      'last_read_done_date': _ms(2026, 2, 20),
      'series_memberships': {
        's1': {'number': 1, 'order': 0},
      },
      'collection_keys': ['c1'],
      'tags': '#classic #reread',
      'reads': [
        {
          'status': 'DONE',
          'start': _ms(2025, 3, 1),
          'end': _ms(2025, 3, 20),
          'star': 3.5,
          'created_at': _ms(2025, 3, 1),
          'read_timer_list': [_sitting(_ms(2025, 3, 5, 20), 30)],
          'page_log_list': [
            _page(_ms(2025, 3, 5, 20), 40),
            _page(_ms(2025, 3, 20, 20), 474),
          ],
        },
        {
          'status': 'DONE',
          'start': _ms(2026, 2, 1),
          'end': _ms(2026, 2, 20),
          'star': 5.0,
          'comment': 'Better again',
          'created_at': _ms(2026, 2, 1),
          'read_timer_list': [_sitting(_ms(2026, 2, 10, 20), 45)],
        },
      ],
    },
  ),
  (
    store: 'books',
    key: 'b2',
    deleted: false,
    value: {
      'title': 'Middlemarch (Provincial Life, #2)',
      'authors': ['George Eliot'],
      'isbn': 'B000000000',
      'book_type': 'ebook',
      'page_type': 'PERCENT',
      'total_page': 100,
      'created_at': _ms(2026, 4, 1),
      'first_read_start_date': _ms(2026, 4, 2),
      'reads': [
        {
          'status': 'PAUSED',
          'start': _ms(2026, 4, 2),
          'end': _never,
          'star': 0.0,
          'created_at': _ms(2026, 4, 2),
        },
      ],
    },
  ),
  (
    store: 'books',
    key: 'b3',
    deleted: true,
    value: {'title': 'Taken out', 'authors': ['Nobody']},
  ),
];

/// [_records] as the older text database.
Future<String> _asText() async {
  final file = File('${testDir.path}/bookmory.db');
  await file.writeAsString([
    '{"version":1,"sembast":1}',
    for (final r in _records) ...[
      jsonEncode({'store': r.store, 'key': r.key, 'value': r.value}),
      if (r.deleted)
        jsonEncode({'store': r.store, 'key': r.key, 'deleted': true}),
    ],
  ].join('\n'));
  return file.path;
}

/// [_records] as the SQLite database Bookmory writes now.
Future<String> _asSqlite() async {
  final path = '${testDir.path}/new_bookmory.db';
  final db = await openDatabase(path);
  await db.execute('CREATE TABLE entry (id INTEGER PRIMARY KEY, store TEXT, '
      'key TEXT, value TEXT, deleted INTEGER)');
  for (final r in _records) {
    await db.insert('entry', {
      'store': r.store,
      'key': r.key,
      'value': jsonEncode(r.value),
      'deleted': r.deleted ? 1 : null,
    });
  }
  await db.close();
  return path;
}

void main() {
  useTestEnv();

  for (final (name, write) in [('SQLite', _asSqlite), ('text', _asText)]) {
    test('a $name export is read', () async {
      pickFile(await write());
      final candidates =
          (await backupService().readImport(ImportSource.bookmory))!;
      expect([
        for (final ImportCandidate(book: b) in candidates)
          (
            b.title, b.author, b.isbn, b.shelfId, b.rating, //
            b.bookTypeId, b.pageCount, b.dateFinished,
            b.seriesName, b.seriesPosition, b.isFavorite,
          ),
      ], [
        ('Emma', 'Jane Austen', '9780000000019', Shelf.finished, 5.0,
          BookType.hardback, 474, '2026-02-20', 'Highbury', 1.0, true),
        // Paused is still being read, and a store's own id is no ISBN.
        ('Middlemarch', 'George Eliot', null, Shelf.currentlyReading, null,
          BookType.ebook, null, null, 'Provincial Life', 2.0, false),
      ]);
      final emma = candidates.first;
      expect(emma.tags, ['classic', 'reread']);
      expect([
        for (final r in emma.reads!)
          (r.status, r.startedAt, r.finishedAt, r.rating, r.review),
      ], [
        (ReadStatus.finished, '2025-03-01', '2025-03-20', 3.5, null),
        (ReadStatus.finished, '2026-02-01', '2026-02-20', 5.0, 'Better again'),
      ]);
      expect([
        for (final s in emma.sessions)
          (s.durationMinutes, s.startPage, s.endPage, s.pagesRead),
      ], [
        (30, 0, 40, 40),
        (null, 40, 474, 434),
        (45, null, null, null),
      ]);
    });
  }

  test('sessions land on the read they fall in', () async {
    pickFile(await _asSqlite());
    final service = backupService();
    final candidates = (await service.readImport(ImportSource.bookmory))!;
    final outcome =
        await service.importCandidates(candidates, ImportSource.bookmory);
    expect((outcome.books, outcome.sessions, outcome.newTags, outcome.failed),
        (2, 3, 2, 0));

    final library = await dumpLibrary();
    final finished = {
      for (final r in library['reads']!) r['id']: r['finished_at'],
    };
    expect({
      for (final s in library['sessions']!)
        (s['date']! as String).substring(0, 10): finished[s['read_id']],
    }, {
      '2025-03-05': startsWith('2025-03-20'),
      '2025-03-20': startsWith('2025-03-20'),
      '2026-02-10': startsWith('2026-02-20'),
    });
    expect(await readProblems(), isEmpty);
  });

  test('a file that is not a Bookmory export is refused in words', () async {
    pickFile('test/fixtures/imports/not_goodreads.csv');
    await expectLater(
        backupService().readImport(ImportSource.bookmory),
        throwsA(isA<ImportFileException>().having(
            (e) => e.message, 'message', contains('Not a Bookmory export'))));
  });
}
