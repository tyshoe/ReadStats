import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/session.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/auto_backup_service.dart';
import 'package:read_stats/data/services/recap_store.dart';
import 'package:read_stats/data/services/top_books_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/backup.dart';
import '../../helpers/fake_backup_destination.dart';
import '../../helpers/test_env.dart';

void main() {
  useTestEnv();

  final service = AutoBackupService.instance;
  late FakeBackupDestination destination;

  // The services outlive a test; their preferences don't.
  setUp(() async {
    await RecapStore.instance.load();
    await TopBooksStore.instance.load();
    await AnalyticsService.instance.setDemoLibrary(false);
    service.useForTest(backupService(), destination = FakeBackupDestination());
  });

  Future<int> addBook(String title) => DatabaseHelper().insertBook({
        'title': title,
        'author': 'A. Writer',
        'book_type_id': 1,
        'date_added': '2026-01-01T00:00:00.000',
      });
  Future<Object?> saved(String key) async =>
      (await SharedPreferences.getInstance()).get('auto_backup_$key');

  test('an empty library and the demo one are not backed up by themselves',
      () async {
    expect(await service.backUpIfWorthIt(), isFalse);
    expect(await saved('last_check'), isNotNull, reason: 'checked today');

    await (await SharedPreferences.getInstance()).clear();
    await addBook('Emma');
    await AnalyticsService.instance.setDemoLibrary(true);
    expect(await service.backUpIfWorthIt(), isFalse);
    expect(await saved('last_check'), isNotNull, reason: 'checked today');
    expect(destination.files, isEmpty);
  });

  test('a day keeps one daily backup, made again only after a change',
      () async {
    await addBook('Emma');
    expect(await service.backUpIfWorthIt(), isTrue);
    expect(await service.backUpIfWorthIt(), isFalse);

    await addBook('Persuasion');
    expect(await service.backUpIfWorthIt(), isTrue);
    expect(destination.files.single.books, 2);
  });

  test('Back up now always adds a file of its own', () async {
    await addBook('Emma');
    await service.backUpIfWorthIt();
    await service.backUpNow();
    await service.backUpNow();
    expect([for (final f in destination.files) f.manual], [true, true, false]);
  });

  test('the newest 7 daily and 5 manual backups are kept, counted apart', () {
    BackupFile file(String id, int day, {bool manual = false}) => BackupFile(
        id: id, name: id, modified: DateTime(2026, 3, day), manual: manual);
    final backups = [
      for (var i = 1; i <= 10; i++) file('daily $i', 29 - i),
      for (var i = 1; i <= 7; i++) file('manual $i', 28 - i, manual: true),
    ]..sort((a, b) => b.modified.compareTo(a.modified));

    expect([for (final f in AutoBackupService.staleBackups(backups)) f.id],
        ['daily 8', 'daily 9', 'daily 10', 'manual 6', 'manual 7']);
  });

  test('a save that fails leaves the older backups and is tried again',
      () async {
    await addBook('Emma');
    await service.backUpNow();
    await service.backUpIfWorthIt();
    await addBook('Persuasion');
    await service.backUpIfWorthIt();
    final before = [for (final f in destination.files) f.id];
    final fingerprint = await saved('fingerprint');

    await addBook('Middlemarch');
    destination.failNextSave = Exception('disk full');
    await expectLater(
        service.backUpIfWorthIt(), throwsA(isA<BackupException>()));

    expect([for (final f in destination.files) f.id], before);
    expect(service.status.value.error, contains('disk full'));
    expect(service.outcome.value!.saved, isFalse);
    expect(await saved('fingerprint'), fingerprint);
    expect(destination.lastZip!.existsSync(), isFalse);

    expect(await service.backUpIfWorthIt(), isTrue);
    expect(service.status.value.error, isNull);
    expect(destination.files.first.books, 3);
  });

  test('being offline is only mentioned when the reader asked for a backup',
      () async {
    await addBook('Emma');
    const offline = SocketException('No network');

    destination.failNextSave = offline;
    await expectLater(
        service.backUpIfWorthIt(), throwsA(isA<BackupException>()));
    expect(service.status.value.error, isNull);
    expect(service.outcome.value, isNull);

    destination.failNextSave = offline;
    await expectLater(service.backUpNow(), throwsA(isA<BackupException>()));
    expect(service.status.value.error, contains('No network'));
  });

  test('a saved backup restores to the same library', () async {
    final id = await addBook('Emma');
    await SessionRepository().addSessionsBatch([
      Session(
        bookId: id,
        pagesRead: 12,
        durationMinutes: 30,
        date: '2026-01-03T20:15:00.000',
      ),
    ]);
    final before = await dumpEverything();
    await service.backUpNow();
    await backupService().deleteAllData();

    final result =
        await service.restore((await service.listBackups()).single);
    expect(result.success, isTrue, reason: result.message);
    expect(await dumpEverything(), before);
  });
}
