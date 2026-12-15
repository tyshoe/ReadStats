import 'package:flutter/material.dart';
import 'package:read_stats/data/models/goal.dart';

/// The color of a met goal: green, unless the accent is itself green-ish,
/// where "done" would read as merely accented — then blue.
Color goalCompletionColor(Color accent) {
  final hue = HSLColor.fromColor(accent).hue;
  if (hue >= 80 && hue <= 170) return const Color(0xFF2196F3);
  return Colors.green.shade600;
}

IconData goalMetricIcon(GoalMetric metric) => switch (metric) {
      GoalMetric.booksFinished => Icons.local_library_rounded,
      GoalMetric.timeReading => Icons.schedule_rounded,
      GoalMetric.pagesRead => Icons.menu_book_rounded,
      GoalMetric.sessions => Icons.event_repeat_rounded,
    };

/// The reader's goals at a glance: a "Goals" heading whose action opens the
/// Goals page, over one card with a progress row per goal. Shown on
/// Profile.
class GoalsSummary extends StatelessWidget {
  final List<(Goal, PeriodProgress)> goals;
  final Color accent;

  /// Opens the Goals page, where goals are set and changed.
  final VoidCallback onOpen;

  const GoalsSummary({
    super.key,
    required this.goals,
    required this.accent,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Like Achievements' "See all": the heading opens where goals live.
          GestureDetector(
            onTap: onOpen,
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                Text(
                  'Goals',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Text(
                  goals.isEmpty ? 'Set a goal' : 'Manage',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (goals.isEmpty)
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: InkWell(
                onTap: onOpen,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.flag, size: 20, color: muted),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'No goals yet. Tap to set one and track your habit.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: InkWell(
                onTap: onOpen,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      for (final (goal, progress) in goals)
                        _GoalRow(goal: goal, progress: progress, accent: accent),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _GoalRow extends StatelessWidget {
  final Goal goal;
  final PeriodProgress progress;
  final Color accent;

  const _GoalRow({
    required this.goal,
    required this.progress,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metric = goal.metric;
    final p = progress;
    final met = p.met;
    // A met goal turns the completion color, so it reads as "done" rather
    // than just accented.
    final completionColor = goalCompletionColor(accent);
    final barColor = met ? completionColor : accent.withAlpha(200);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(goalMetricIcon(metric), size: 20, color: accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      metric.label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      goal.period.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    if (met)
                      Icon(Icons.check_circle, size: 16, color: completionColor),
                    if (met) const SizedBox(width: 4),
                    Text(
                      '${metric.cardDisplay(p.actual)} / ${metric.unitLabel(p.target)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: p.ratio,
                    minHeight: 6,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation(barColor),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
