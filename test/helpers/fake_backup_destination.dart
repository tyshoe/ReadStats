import 'dart:io';
import 'dart:typed_data';

import 'package:read_stats/data/services/auto_backup_service.dart';

/// Somewhere to back up to that only exists in memory.
class FakeBackupDestination implements BackupDestination {
  /// Newest first, as the real ones list them.
  final files = <BackupFile>[];
  final _contents = <String, Uint8List>{};
  var _nextId = 1;

  /// Thrown by the next [save] in place of saving.
  Object? failNextSave;

  /// The zip the last [save] was handed.
  File? lastZip;

  @override
  BackupDestinationKind get kind => BackupDestinationKind.folder;

  @override
  String get label => 'Backups';

  @override
  String get restoreSource => 'folder';

  @override
  Future<void> prepare({required bool interactive}) async {}

  @override
  Future<List<BackupFile>> list() async => [...files];

  @override
  Future<void> save(
    File zip, {
    required String name,
    required BackupFile? replace,
    required BackupMeta meta,
    void Function(int done, int total)? progress,
  }) async {
    lastZip = zip;
    if (failNextSave case final error?) {
      failNextSave = null;
      throw error;
    }
    final id = '${_nextId++}';
    _contents[id] = await zip.readAsBytes();
    if (replace != null) await remove(replace);
    files.insert(
      0,
      BackupFile(
        id: id,
        name: name,
        modified: DateTime.now(),
        day: meta.day,
        books: meta.books,
        sessions: meta.sessions,
        manual: meta.manual,
      ),
    );
  }

  @override
  Future<void> remove(BackupFile file) async {
    files.removeWhere((f) => f.id == file.id);
    _contents.remove(file.id);
  }

  @override
  Future<void> fetch(
    BackupFile file,
    File into, {
    void Function(int done, int? total)? progress,
  }) => into.writeAsBytes(_contents[file.id]!);

  @override
  Future<void> forget() async {}

  @override
  BackupException describe(Object error) =>
      error is BackupException ? error : BackupException('Not saved: $error');
}
