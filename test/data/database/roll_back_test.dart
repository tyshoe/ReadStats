import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/database/database_helper.dart';

import '../../helpers/db_dump.dart';
import '../../helpers/test_env.dart';

void main() {
  useTestEnv();

  File file(String suffix) => File('${testDir.path}/books.db$suffix');

  test('a restore the app closed during is undone at the next launch',
      () async {
    final db = DatabaseHelper();
    await db.insertBook({'title': 'Emma'});
    final before = await dumpLibrary();
    await db.snapshot();
    await db.deleteAllBooks();
    await db.insertBook({'title': 'Half restored'});
    await DatabaseHelper.resetForTest();
    // Left by the write that was cut off. Beside the copy put back, it would
    // undo the wrong file.
    await file('-journal').writeAsString('half a write');

    expect(await DatabaseHelper.rollBackUnfinished(), isTrue);
    expect(file('-journal').existsSync(), isFalse);
    expect(file('.before_restore').existsSync(), isFalse);
    expect(await dumpLibrary(), before);
  });

  test('a copy left by an earlier version is deleted, not put back', () async {
    await DatabaseHelper().insertBook({'title': 'Emma'});
    await DatabaseHelper.resetForTest();
    final library = await file('').readAsBytes();
    await file('.snapshot').writeAsString('an old library');

    expect(await DatabaseHelper.rollBackUnfinished(), isFalse);
    expect(file('.snapshot').existsSync(), isFalse);
    expect(await file('').readAsBytes(), library);
  });

  test('with no copy, the library is left alone', () async {
    await DatabaseHelper().insertBook({'title': 'Emma'});
    await DatabaseHelper.resetForTest();
    final library = await file('').readAsBytes();

    expect(await DatabaseHelper.rollBackUnfinished(), isFalse);
    expect(await file('').readAsBytes(), library);
  });
}
