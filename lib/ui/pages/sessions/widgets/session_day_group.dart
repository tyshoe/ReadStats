import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/large_text.dart';

/// `45 min`, `1h`, `1h 20m`.
String formatSessionMinutes(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

/// One day of the session list: a heading with the day's total time, then
/// the day's sessions as rows in a single card, newest first — the card and
/// rows of Profile's Recent activity.
///
/// Each session carries its book under `book`. Rows open the session on tap
/// and delete on a swipe to the left, after [confirmDelete] agrees.
class SessionDayGroup extends StatelessWidget {
  final DateTime day;
  final List<Map<String, dynamic>> sessions;
  final void Function(Map<String, dynamic> session) onTap;
  final Future<bool> Function() confirmDelete;
  final void Function(Map<String, dynamic> session) onDeleted;

  const SessionDayGroup({
    super.key,
    required this.day,
    required this.sessions,
    required this.onTap,
    required this.confirmDelete,
    required this.onDeleted,
  });

  String _dayLabel() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(DateTime(day.year, day.month, day.day)).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('EEEE, MMM d').format(day);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = sessions.fold<int>(
      0,
      (sum, s) => sum + (int.tryParse(s['duration_minutes']?.toString() ?? '') ?? 0),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      _dayLabel(),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                if (total > 0)
                  Text(
                    formatSessionMinutes(total),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final session in sessions)
                    _SessionRow(
                      session: session,
                      onTap: () => onTap(session),
                      confirmDelete: confirmDelete,
                      onDeleted: () => onDeleted(session),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  final Map<String, dynamic> session;
  final VoidCallback onTap;
  final Future<bool> Function() confirmDelete;
  final VoidCallback onDeleted;

  const _SessionRow({
    required this.session,
    required this.onTap,
    required this.confirmDelete,
    required this.onDeleted,
  });

  // Profile's activity rows: a 36-wide leading slot holding a 30-wide cover.
  static const double _leadingSize = 36;
  static const double _coverWidth = 30;
  static const double _coverHeight = 45;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final book = session['book'] as Map<String, dynamic>?;
    final coverPath = book?['cover_path'] as String?;
    final isAudio = book?['book_type_id'] == BookType.audiobook;

    final pages = int.tryParse(session['pages_read']?.toString() ?? '') ?? 0;
    final minutes = int.tryParse(session['duration_minutes']?.toString() ?? '') ?? 0;
    final date = DateTime.tryParse(session['date']?.toString() ?? '');

    // A session logged with a date but no time sits at midnight exactly;
    // showing "12:00 AM" for it would be a time nobody read at.
    final hasTime = date != null &&
        (date.hour | date.minute | date.second | date.millisecond) != 0;
    final meta = [
      if (hasTime) TimeOfDay.fromDateTime(date).format(context),
      if (pages > 0) '$pages pages',
      if (pages > 0 && minutes > 0) '${(pages / minutes * 60).round()}/hr',
    ].join('  ·  ');

    // Beside the book, or under it with large text.
    final large = hasLargeText(context);
    final time = Text(
      formatSessionMinutes(minutes),
      style: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );

    final cover = coverPath != null && coverPath.isNotEmpty
        ? BookCover(
            path: coverPath,
            semanticLabel: null,
            shape: book?['cover_shape'] as int?,
            width: _coverWidth,
            borderRadius: 4,
          )
        : Container(
            width: _coverWidth,
            height: _coverHeight,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(
              isAudio ? Icons.headphones : Icons.menu_book,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
          );

    return Dismissible(
      key: ValueKey(session['id']),
      direction: DismissDirection.endToStart,
      background: Container(
        color: scheme.error,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(Icons.delete, color: scheme.onError),
      ),
      confirmDismiss: (_) => confirmDelete(),
      onDismissed: (_) => onDeleted(),
      child: Semantics(
        button: true,
        // The swipe, for screen readers: there is no other way to delete one.
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Delete session'): () async {
            if (await confirmDelete()) onDeleted();
          },
        },
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: _leadingSize,
                  height: _coverHeight,
                  child: Center(child: cover),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book?['title'] as String? ?? 'Unknown book',
                        maxLines: linesOf(context),
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          meta,
                          maxLines: linesOf(context),
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (large && minutes > 0) time,
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (!large && minutes > 0) time,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
