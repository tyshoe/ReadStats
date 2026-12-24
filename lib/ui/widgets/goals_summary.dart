import 'package:flutter/material.dart';
import 'package:read_stats/data/models/goal.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/large_text.dart';

/// The color of a met goal: green, unless the accent is itself green-ish,
/// where "done" would read as merely accented — then blue.
Color goalCompletionColor(Color accent) {
  final hue = HSLColor.fromColor(accent).hue;
  if (hue >= 80 && hue <= 170) return const Color(0xFF2196F3);
  return Colors.green.shade600;
}

IconData goalMetricIcon(GoalMetric metric) => switch (metric) {
      GoalMetric.booksFinished => Icons.library_add_check_rounded,
      GoalMetric.timeReading => Icons.schedule_rounded,
      GoalMetric.pagesRead => Icons.menu_book_rounded,
      GoalMetric.sessions => Icons.event_repeat_rounded,
    };

/// A goal's mark wherever one shows: what it counts, in a rounded square.
/// Medals are round, so a goal — a target the reader set — never reads as
/// one. [color] is the accent, or the completion color once met.
class GoalBadge extends StatelessWidget {
  final GoalMetric metric;
  final Color color;
  final double size;

  const GoalBadge({
    super.key,
    required this.metric,
    required this.color,
    this.size = 36,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(goalMetricIcon(metric), size: size * 0.5, color: color),
    );
  }
}

/// How far a goal has got, beside its bar: "9 / 12 books", with a tick once
/// met. How far past the target it went, the bar shows.
class GoalTally extends StatelessWidget {
  final GoalMetric metric;
  final int actual;
  final int target;
  final bool met;
  final Color completionColor;

  const GoalTally({
    super.key,
    required this.metric,
    required this.actual,
    required this.target,
    required this.met,
    required this.completionColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (met) ...[
          Icon(Icons.check_circle, size: 16, color: completionColor),
          const SizedBox(width: 4),
        ],
        Text(
          metric.fraction(actual, target),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// The colour a goal's bar runs into past its target: the completion color
/// turned brighter and nudged round the wheel (green toward mint), so the
/// extra reads as the same bar running hot rather than another thing.
Color goalOverdriveColor(Color completion) {
  final hsl = HSLColor.fromColor(completion);
  return hsl
      .withHue((hsl.hue + 22) % 360)
      .withSaturation((hsl.saturation + 0.15).clamp(0.0, 1.0))
      .withLightness((hsl.lightness + 0.07).clamp(0.0, 0.7))
      .toColor();
}

/// A goal's progress bar. Short of the target it fills toward it. Past it,
/// the bar stretches to the total and contrast does the telling: the share
/// up to the target steps down to a quiet green, a line marks where the
/// target fell, and the extra beyond it is the one bright part, in
/// [goalOverdriveColor].
///
/// [segmented] draws one block per book or session, for small whole-number
/// targets; past the target the line sits between the blocks and the extra
/// ones follow it. Too many blocks to read falls back to the plain bar.
class GoalBar extends StatelessWidget {
  final int actual;
  final int target;

  /// The fill while short of the target.
  final Color color;
  final Color completionColor;
  final double height;
  final bool segmented;

  const GoalBar({
    super.key,
    required this.actual,
    required this.target,
    required this.color,
    required this.completionColor,
    this.height = 6,
    this.segmented = false,
  });

  static const _maxSegments = 24;
  static const _lineWidth = 2.5;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final track = cs.surfaceContainerHighest;
    final met = target > 0 && actual >= target;
    final over = met && actual > target;
    final fill = met ? completionColor : color;
    // Past the target the met share recedes so the extra can lead.
    final quiet = Color.lerp(track, completionColor, 0.72)!;
    final hot = goalOverdriveColor(completionColor);
    final radius = BorderRadius.circular(height / 2);
    final line = Container(
      width: _lineWidth,
      height: height + 8,
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(2),
      ),
    );

    final blocks = actual > target ? actual : target;
    if (segmented && blocks <= _maxSegments) {
      return SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < blocks; i++) ...[
              if (over && i == target)
                SizedBox(
                  width: 7,
                  child: OverflowBox(maxHeight: height + 8, child: line),
                ),
              Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  decoration: BoxDecoration(
                    color: i >= target
                        ? hot
                        : i >= actual
                        ? track
                        : over
                        ? quiet
                        : fill,
                    borderRadius: radius,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    if (!over) {
      return ClipRRect(
        borderRadius: radius,
        // Always beside its figures, and read aloud it would turn the card
        // around it from a button into a bare number.
        child: ExcludeSemantics(
          child: LinearProgressIndicator(
            value: target <= 0 ? 0 : (actual / target).clamp(0.0, 1.0),
            minHeight: height,
            backgroundColor: track,
            valueColor: AlwaysStoppedAnimation(fill),
          ),
        ),
      );
    }

    // At least a short stub of extra, so a page or a minute over still shows.
    final minExtra = (target / 25).ceil();
    final extra = actual - target > minExtra ? actual - target : minExtra;
    return LayoutBuilder(
      builder: (context, box) {
        final at = box.maxWidth * target / (target + extra);
        return SizedBox(
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: radius,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: at, child: ColoredBox(color: quiet)),
                      Expanded(child: ColoredBox(color: hot)),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: (at - _lineWidth / 2).clamp(
                  0.0,
                  box.maxWidth - _lineWidth,
                ),
                top: -4,
                child: line,
              ),
            ],
          ),
        );
      },
    );
  }
}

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
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Like Achievements' "See all": the heading opens where goals live.
          Semantics(
            container: true,
            button: true,
            header: true,
            child: GestureDetector(
              onTap: onOpen,
              behavior: HitTestBehavior.opaque,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: kMinInteractiveDimension,
                ),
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
                      color: theme.colorScheme.accentText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              ),
            ),
          ),
          if (goals.isEmpty)
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Semantics(
                container: true,
                button: true,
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
              ),
            )
          else
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Semantics(
                container: true,
                button: true,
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
          GoalBadge(
            metric: metric,
            color: met ? completionColor : accent,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                EndsRow(
                  start: Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                    Text(
                      metric.label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      goal.period.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    ],
                  ),
                  end: GoalTally(
                      metric: metric,
                      actual: p.actual,
                      target: p.target,
                      met: met,
                      completionColor: completionColor,
                    ),
                ),
                const SizedBox(height: 8),
                GoalBar(
                  actual: p.actual,
                  target: p.target,
                  color: barColor,
                  completionColor: completionColor,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
