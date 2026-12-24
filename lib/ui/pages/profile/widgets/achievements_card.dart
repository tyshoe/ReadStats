import 'package:flutter/material.dart';
import 'package:read_stats/domain/badges.dart';
import 'package:read_stats/domain/reading_activity.dart';
import 'package:read_stats/domain/reading_stats.dart';
import 'package:read_stats/domain/seasons.dart';
import 'package:read_stats/ui/pages/profile/activity_page.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/season_mark.dart';

/// Profile's Achievements section: the medals most recently earned, lifetime
/// and seasonal together, and the one nearest to being earned next. Both
/// walls are a tap away, on the Achievements screen.
class AchievementsCard extends StatelessWidget {
  static const _recentMedalCount = 3;

  final List<Map<String, dynamic>> books;
  final List<Map<String, dynamic>> sessions;

  /// Lifetime stats.
  final ReadingStats stats;

  /// The activity feed, newest first; its medal entries are the recent ones.
  final List<ActivityEntry> activity;
  final Color accent;

  /// Opens the Achievements screen.
  final VoidCallback onOpen;

  /// Opens a medal's ladder — a seasonal one against its season.
  final void Function(ReadingGoal goal, Season? season) onMedalTap;

  const AchievementsCard({
    super.key,
    required this.books,
    required this.sessions,
    required this.stats,
    required this.activity,
    required this.accent,
    required this.onOpen,
    required this.onMedalTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final season = Season.of(DateTime.now());
    final inSeason = seasonStats(season, books, sessions);

    final recent = activity
        .where((e) => e.kind == ActivityKind.badge)
        .take(_recentMedalCount)
        .toList();

    // Every medal with a rung still to reach, nearest first, as the share of
    // the way to that rung. Ones not started yet aren't "next".
    final upcoming = <(double, ReadingGoal, GoalTier, ReadingStats, Season?)>[
      for (final (goals, stats, of) in [
        (kSeasonGoals, inSeason, season as Season?),
        (kGoals, this.stats, null as Season?),
      ])
        for (final goal in goals)
          if (goal.nextTier(stats) case final next?)
            if (goal.measure(stats) > 0)
              (goal.measure(stats) / next.threshold, goal, next, stats, of),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    // With nothing earned yet the card is all "next"; otherwise one is enough.
    final next = upcoming.take(recent.isEmpty ? _recentMedalCount : 1);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                    'Achievements',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'See all',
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
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The two walls side by side, each its count and how full it
                // is — read like the stats row above, not as one long line.
                Semantics(
                  container: true,
                  button: true,
                  child: InkWell(
                    onTap: onOpen,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: ShareRow(
                              spacing: 16,
                              children: [
                                _wallTally(
                                  theme,
                                  icon: season.icon,
                                  color: season.color,
                                  label: season.name,
                                  earned: earnedSeasonMilestones(inSeason),
                                  total: totalSeasonMilestones,
                                ),
                                _wallTally(
                                  theme,
                                  icon: Icons.workspace_premium_rounded,
                                  color: accent,
                                  label: 'Lifetime',
                                  earned: earnedMilestones(stats),
                                  total: totalMilestones,
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right, size: 20, color: muted),
                        ],
                      ),
                    ),
                  ),
                ),
                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: theme.dividerColor.withAlpha(60),
                ),
                const SizedBox(height: 4),
                if (recent.isEmpty && next.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Text(
                      'Finish a book or log a session to earn your first '
                      'medal.',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ),
                for (final e in recent)
                  ActivityTile(
                    entry: e,
                    accent: accent,
                    onTap: () => onMedalTap(e.badge!, e.season),
                  ),
                for (final (share, goal, tier, stats, of) in next)
                  _nextMedal(context, theme, share, goal, tier, stats, of),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// One wall's count: its mark and name over "18 of 40", and a thin bar of
  /// how much of it is earned, in its own colour.
  Widget _wallTally(
    ThemeData theme, {
    required IconData icon,
    required Color color,
    required String label,
    required int earned,
    required int total,
  }) {
    final muted = theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(color: muted),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$earned',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(
                text: ' of $total',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          // Its figures are in the line above.
          child: ExcludeSemantics(
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : earned / total,
              minHeight: 4,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ),
      ],
    );
  }

  /// A medal not yet earned and how far along it is: "Next: Half Dozen",
  /// "Fall 2026 · 5 of 6 books", and a bar.
  Widget _nextMedal(
    BuildContext context,
    ThemeData theme,
    double share,
    ReadingGoal goal,
    GoalTier tier,
    ReadingStats stats,
    Season? season,
  ) {
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        onTap: () => onMedalTap(goal, season),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              // Matches the medal rows above it, but unearned: no tier colour.
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(goal.icon, size: 18, color: muted),
                  ),
                  if (season != null)
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: SeasonMark(
                        season: season,
                        size: 18,
                        cutout: theme.cardTheme.color ??
                            theme.colorScheme.surfaceContainerLow,
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        style: theme.textTheme.bodyMedium,
                        children: [
                          const TextSpan(text: 'Next: '),
                          TextSpan(
                            text: tier.title,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      maxLines: linesOf(context),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${season?.name ?? 'Lifetime'} · '
                      '${goal.formatShortValue(goal.measure(stats))} of '
                      '${goal.formatValue(tier.threshold)}',
                      maxLines: linesOf(context),
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value: share.clamp(0, 1).toDouble(),
                          minHeight: 4,
                          backgroundColor:
                              theme.colorScheme.surfaceContainerHighest,
                          valueColor: AlwaysStoppedAnimation(accent),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
