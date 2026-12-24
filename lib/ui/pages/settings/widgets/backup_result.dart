import 'package:flutter/material.dart';
import 'package:read_stats/data/services/auto_backup_service.dart';
import 'package:read_stats/ui/pages/settings/widgets/restore_sheet.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/top_notice.dart';

/// How a backup ended, in words: "Backed up to Google Drive" and what went
/// in, or why it didn't finish. Said the same on the page and in the
/// heads-up card.
({String title, String body}) backupOutcomeText(BackupOutcome outcome) {
  if (!outcome.saved) {
    return (title: 'Backup didn’t finish', body: outcome.error!);
  }
  final where = switch (outcome.kind) {
    BackupDestinationKind.drive => 'Google Drive',
    BackupDestinationKind.folder => 'your folder',
  };
  String n(int? count, String word) =>
      count == null ? '' : '$count ${count == 1 ? word : '${word}s'}';
  return (
    title: outcome.manual
        ? 'Backed up to $where'
        : 'Automatic backup saved to $where',
    body: [
      n(outcome.books, 'book'),
      n(outcome.sessions, 'session'),
      n(outcome.covers, 'cover'),
      if (outcome.sizeBytes != null) backupSizeLabel(outcome.sizeBytes!),
    ].where((part) => part.isNotEmpty).join(' · '),
  );
}

/// [outcome] as a heads-up card, for when Backup & Restore isn't open.
TopNotice backupOutcomeNotice(BackupOutcome outcome) {
  final text = backupOutcomeText(outcome);
  return TopNotice(
    icon: outcome.saved ? Icons.cloud_done : Icons.error,
    title: text.title,
    body: text.body,
    isError: !outcome.saved,
  );
}

enum ResultTone { success, error, neutral }

/// How a job on Backup & Restore ended, where its steps were: a tinted
/// panel that stays until it's closed or the page is left, so it can't be
/// missed the way a passing snackbar can.
class ResultPanel extends StatelessWidget {
  final ResultTone tone;
  final String title;
  final String? body;
  final VoidCallback onClose;

  const ResultPanel({
    super.key,
    required this.tone,
    required this.title,
    this.body,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (background, foreground, icon) = switch (tone) {
      ResultTone.success => (
          colors.primary.withAlpha(30),
          colors.accentText,
          Icons.check_circle,
        ),
      ResultTone.error => (
          colors.errorContainer,
          colors.onErrorContainer,
          Icons.error,
        ),
      ResultTone.neutral => (
          colors.surfaceContainerHighest,
          colors.onSurfaceVariant,
          Icons.info,
        ),
    };
    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, color: foreground, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: tone == ResultTone.error ? foreground : null,
                  ),
                ),
                if (body != null && body!.isNotEmpty)
                  Text(
                    body!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: tone == ResultTone.error
                          ? foreground
                          : colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            visualDensity: VisualDensity.compact,
            tooltip: 'Dismiss',
            color: colors.onSurfaceVariant,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
