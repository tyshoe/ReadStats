import 'package:flutter/foundation.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';

/// Moves [ids] to Recently Deleted and offers to undo it from the snackbar.
/// [onRestored] runs after an undo, for a page that doesn't reload itself on
/// book changes.
Future<void> deleteBooksWithUndo(
  BookRepository repository,
  List<int> ids, {
  VoidCallback? onRestored,
}) async {
  final kept = List<int>.of(ids);
  await repository.deleteBooks(kept);
  final count = kept.length;
  AppSnackbar.show(
    count == 1
        ? 'Moved to Recently Deleted'
        : '$count books moved to Recently Deleted',
    actionLabel: 'Undo',
    onAction: () async {
      final restored = await repository.restoreDeletedBooks(kept);
      if (restored == 0) return;
      AnalyticsService.instance
          .booksRestored(source: 'undo', count: restored);
      onRestored?.call();
    },
  );
}
