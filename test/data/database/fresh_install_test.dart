import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:sqflite/sqflite.dart';

import '../../helpers/db_dump.dart';
import '../../helpers/test_env.dart';

void main() {
  useTestEnv();

  test('a new library opens at the current version with every table', () async {
    final db = await DatabaseHelper().database;
    expect(await db.getVersion(), 21);

    final library = await dumpLibrary();
    expect(library.keys, {
      'book_tags', 'book_types', 'books', 'deleted_books', //
      'goal_target_changes', 'goals', 'planner_books', 'reads',
      'series', 'series_placeholders', 'sessions', 'shelves', 'tags',
    });
    // Nothing in it but the shelves and formats every library starts with.
    expect({
      for (final MapEntry(:key, :value) in library.entries)
        if (value.isNotEmpty) key: [for (final row in value) row['name']],
    }, {
      'book_types': ['Paperback', 'Hardback', 'EBook', 'Audiobook'],
      'shelves': [
        'Currently Reading', 'Want to Read', 'Finished', 'Unfinished', //
      ],
    });
  });

  test('foreign keys are on', () async {
    final db = await DatabaseHelper().database;
    expect(await db.rawQuery('PRAGMA foreign_keys'), [
      {'foreign_keys': 1},
    ]);
  });
}
