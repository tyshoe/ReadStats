import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/ui/pages/settings/widgets/restore_sheet.dart';

/// What a backup holds, a row each — set beside the library as it is now
/// when [now] is given, with each number the backup has less of (what
/// restoring it would lose) in red.
///
/// A number the backup doesn't know shows as "…" while [loading] (it is
/// being read), else "—".
class BackupNumbers extends StatelessWidget {
  final BackupInfo backup;
  final BackupInfo? now;
  final bool loading;

  const BackupNumbers({
    super.key,
    required this.backup,
    this.now,
    this.loading = false,
  });

  /// Whether any of the backup's numbers is less than the library's.
  static bool losesAny(BackupInfo backup, BackupInfo now) =>
      _rows(backup, now, loading: false).any((row) => row.less);

  /// Whether [backup] knows more than its books and sessions — backups made
  /// before the rest was recorded don't.
  static bool hasDetails(BackupInfo backup) =>
      backup.covers != null ||
      backup.tags != null ||
      backup.goals != null ||
      backup.lastSession != null;

  static List<_Row> _rows(BackupInfo backup, BackupInfo? now,
      {required bool loading}) {
    final missing = loading ? '…' : '—';
    final format = NumberFormat.decimalPattern();
    _Row count(String label, int? theirs, int? ours) => _Row(
          label: label,
          backup: theirs == null ? missing : format.format(theirs),
          now: ours == null ? '—' : format.format(ours),
          less: theirs != null && ours != null && theirs < ours,
        );
    String day(DateTime? when) =>
        when == null ? 'None' : backupTimeLabel(when, dayOnly: true);
    final last = backup.lastSession, ours = now?.lastSession;
    // A session date is only known once the rest is; before that, "None"
    // would be wrong.
    final lastKnown = last != null || hasDetails(backup);
    return [
      count('Books', backup.books, now?.books),
      count('Sessions', backup.sessions, now?.sessions),
      count('Covers', backup.covers, now?.covers),
      count('Tags', backup.tags, now?.tags),
      count('Goals', backup.goals, now?.goals),
      _Row(
        label: 'Last session',
        backup: lastKnown ? day(last) : missing,
        now: day(ours),
        // By day, as shown: a same-day difference isn't one to see.
        less: lastKnown &&
            ours != null &&
            (last == null ||
                DateUtils.dateOnly(last).isBefore(DateUtils.dateOnly(ours))),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final heading =
        theme.textTheme.labelMedium?.copyWith(color: colors.onSurfaceVariant);
    final body = theme.textTheme.bodyMedium;
    const figures = [FontFeature.tabularFigures()];
    final compare = now != null;

    Widget cell(Widget child, {bool gap = false}) => Padding(
          padding: EdgeInsets.only(top: 6, bottom: 6, left: gap ? 24 : 0),
          child: child,
        );
    return Table(
      columnWidths: {
        0: const FlexColumnWidth(),
        1: const IntrinsicColumnWidth(),
        if (compare) 2: const IntrinsicColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        if (compare)
          TableRow(children: [
            const SizedBox.shrink(),
            cell(Text('Backup', textAlign: TextAlign.end, style: heading)),
            cell(
              Text('Your library', textAlign: TextAlign.end, style: heading),
              gap: true,
            ),
          ]),
        for (final row in _rows(backup, now, loading: loading))
          TableRow(children: [
            cell(Text(row.label, style: body)),
            cell(Text(
              row.backup,
              textAlign: TextAlign.end,
              style: body?.copyWith(
                fontWeight: FontWeight.bold,
                fontFeatures: figures,
                color: row.less ? colors.error : null,
              ),
            )),
            if (compare)
              cell(
                Text(
                  row.now,
                  textAlign: TextAlign.end,
                  style: body?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFeatures: figures,
                  ),
                ),
                gap: true,
              ),
          ]),
      ],
    );
  }
}

class _Row {
  final String label;
  final String backup;
  final String now;
  final bool less;

  const _Row({
    required this.label,
    required this.backup,
    required this.now,
    required this.less,
  });
}
