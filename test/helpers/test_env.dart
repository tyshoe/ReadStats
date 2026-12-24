import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show databaseFactory;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, databaseFactoryFfiNoIsolate, sqfliteFfiInit;

/// The running test's own folder. `books.db` is created in it, and
/// path_provider's folders are inside it.
late Directory testDir;

/// Gives every test in the file real SQLite, folders of its own and empty
/// preferences. Call it first in `main`.
///
/// [widgets] is for tests using `testWidgets`, whose fake clock never lets
/// SQLite's isolate answer.
void useTestEnv({bool widgets = false}) {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  sqfliteFfiInit();

  setUp(() async {
    testDir = await Directory.systemTemp.createTemp('read_stats_test');
    databaseFactory =
        widgets ? databaseFactoryFfiNoIsolate : databaseFactoryFfi;
    await databaseFactory.setDatabasesPath(testDir.path);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProvider,
      (call) async =>
          (await Directory('${testDir.path}/${call.method}').create()).path,
    );
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    await DatabaseHelper.resetForTest();
    await _delete(testDir);
  });
}

/// A restore returns while old covers are still being compacted, and Windows
/// won't delete a folder in use: try for a second before giving up.
Future<void> _delete(Directory dir) async {
  for (var attempt = 1;; attempt++) {
    try {
      return await dir.delete(recursive: true).then((_) {});
    } on FileSystemException {
      if (attempt == 20) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
}
