import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/database/database_helper.dart';

import '../../helpers/db_schema.dart';
import '../../helpers/test_env.dart';

void main() {
  useTestEnv();

  test('the tables only change along with the database version', () async {
    final db = await DatabaseHelper().database;
    final saved = File('test/fixtures/schema/v21.txt').readAsStringSync();
    expect(
      await describeSchema(db),
      saved.replaceAll('\r\n', '\n'),
      reason: 'The tables of a new library changed. Readers who already have '
          'the app only get that from an upgrade: raise _databaseVersion, add '
          'an upgrade step to _onUpgrade, and save the new schema as '
          'test/fixtures/schema/v<version>.txt for the tests to compare with.',
    );
  });
}
