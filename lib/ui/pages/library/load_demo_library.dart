import 'package:flutter/material.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/goal_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/services/milestone_service.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/import_progress_dialog.dart';

/// Fills an empty library with the demo one, once the reader has been told
/// how to get rid of it again. A library without books can still have goals,
/// tags and deleted books that could be restored; loading the demo clears
/// them, so the question names the ones there are.
Future<void> loadDemoLibrary(
  BuildContext context,
  ImportExportService service,
) async {
  final (goals, tags, deleted) = await (
    GoalRepository().getGoals(),
    TagRepository().getAllTags(),
    BookRepository().getDeletedBooks(),
  ).wait;
  if (!context.mounted) return;
  final lost = [
    if (goals.isNotEmpty) 'goals',
    if (tags.isNotEmpty) 'tags',
    if (deleted.isNotEmpty) 'recently deleted books',
  ];
  final list = lost.length < 2
      ? lost.join()
      : '${lost.take(lost.length - 1).join(', ')} and ${lost.last}';

  final load = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Explore with Demo Data?'),
      content: Text(
        'This fills ReadStats with sample books and reading, so you can look '
        'around.${lost.isEmpty ? '' : ' It deletes the $list you have now.'}'
        '\n\nWhen you’re ready for your own books, choose Delete All Data in '
        'Settings.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('Load'),
        ),
      ],
    ),
  );
  if (load != true || !context.mounted) return;
  if (importBanner.value != null) {
    AppSnackbar.show('An import is already running.');
    return;
  }

  final progress = ValueNotifier<ImportProgress?>(null);
  final navigator = Navigator.of(context, rootNavigator: true);
  navigator.push(
    DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ImportProgressDialog(progress: progress),
    ),
  );
  // A whole library at once isn't something to celebrate medal by medal.
  MilestoneService.beginBulkChange();
  final ImportExportResult result;
  try {
    result = await service.loadDemoData(
      onlyIfEmpty: true,
      onProgress: (value) => progress.value = value,
    );
  } finally {
    MilestoneService.endBulkChange();
    navigator.pop();
  }
  AppSnackbar.show(result.message, isError: !result.success);
}
