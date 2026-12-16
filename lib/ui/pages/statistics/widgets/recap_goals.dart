import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/goal.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/ui/widgets/goals_summary.dart';

/// How the reader's goals came out for the recap's month: each monthly goal
/// met or how far short, each yearly goal where it stood when the month ended
/// and whether that was on pace. Rows look like Profile's goal rows, so a goal
/// reads the same wherever it shows; the recap's section heading names them.
class RecapGoalsList extends StatelessWidget {
  final MonthlyRecap recap;
  final List<RecapGoal> goals;

  const RecapGoalsList({super.key, required this.recap, required this.goals});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final goal in goals) _RecapGoalRow(recap: recap, goal: goal),
      ],
    );
  }
}

class _RecapGoalRow extends StatelessWidget {
  final MonthlyRecap recap;
  final RecapGoal goal;

  const _RecapGoalRow({required this.recap, required this.goal});

  /// Which stretch the figure covers: the month, or the year up to its end.
  String get _period {
    if (goal.goal.period == GoalPeriod.monthly) return 'Monthly';
    if (goal.inProgress) return '${recap.year} so far';
    final lastDay = DateTime(recap.year, recap.month, recap.daysInMonth);
    return '${recap.year} by ${DateFormat('MMM d').format(lastDay)}';
  }

  /// What's left to say once the bar has shown how far it got — nothing for
  /// a goal met.
  String? get _status {
    if (goal.met) return null;
    final unit = goal.goal.metric.unitLabel;
    if (goal.goal.period == GoalPeriod.monthly) {
      return goal.inProgress
          ? '${unit(goal.remaining)} to go'
          : '${unit(goal.remaining)} short';
    }
    return goal.behind > 0 ? '${unit(goal.behind)} behind pace' : 'On pace';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final metric = goal.goal.metric;
    final accent = cs.primary;
    final completion = goalCompletionColor(accent);
    final muted = theme.textTheme.labelSmall?.copyWith(
      color: cs.onSurfaceVariant,
    );
    final status = _status;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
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
                    Flexible(
                      child: Text(
                        _period,
                        style: muted,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Spacer(),
                    if (goal.met) ...[
                      Icon(Icons.check_circle, size: 16, color: completion),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      '${metric.cardDisplay(goal.actual)} / '
                      '${metric.unitLabel(goal.target)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: goal.ratio,
                    minHeight: 6,
                    backgroundColor: cs.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation(
                      goal.met ? completion : accent.withAlpha(200),
                    ),
                  ),
                ),
                if (status != null) ...[
                  const SizedBox(height: 4),
                  Text(status, style: muted),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
