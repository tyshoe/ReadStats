import 'package:flutter/material.dart';
import 'package:read_stats/data/models/goal.dart';
import 'package:read_stats/data/services/goal_achievement_service.dart';
import 'package:read_stats/data/services/milestone_service.dart';
import 'package:read_stats/domain/badges.dart';
import 'package:read_stats/domain/reading_stats.dart';
import 'package:read_stats/domain/seasons.dart';
import 'package:read_stats/ui/pages/profile/milestone_celebration_page.dart';

/// Debug builds only: plays the celebration screen with sample achievements,
/// so its design and animation can be checked without earning anything. Built
/// through the real [Celebration] constructors, from made-up stats, so the
/// tier names, totals and "Next" lines are the app's own. Nothing is saved.
Future<void> showCelebrationTester(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheet) {
      void play(List<Celebration> celebrations) {
        Navigator.pop(sheet);
        Navigator.of(
          context,
        ).push(MilestoneCelebrationPage.route(celebrations: celebrations));
      }

      Widget option(
        IconData icon,
        String title,
        String subtitle,
        List<Celebration> Function() build,
      ) => ListTile(
        leading: Icon(icon, color: cs.primary),
        title: Text(title),
        subtitle: Text(subtitle),
        onTap: () => play(build()),
      );

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurfaceVariant.withAlpha(80),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                'Preview celebration',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Debug builds only. Sample achievements; nothing is saved.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            const Divider(height: 1),
            option(
              Icons.military_tech,
              'One medal',
              'Gold · Books finished',
              () => [_badge('books')],
            ),
            option(
              Icons.flag,
              'One goal',
              'Weekly sessions goal met',
              () => [_weeklyGoal()],
            ),
            option(
              Icons.bedtime,
              'Just for fun',
              'A one-off: Night Owl',
              () => [_badge('night_owl')],
            ),
            option(
              Icons.auto_awesome,
              'Several at once',
              'Goals, season medals and lifetime medals together',
              () => [
                _weeklyGoal(),
                _yearlyGoal(),
                ..._seasonBadges().take(2),
                _badge('books'),
                _badge('pages'),
                _badge('authors'),
                _badge('early_bird'),
              ],
            ),
            option(
              Icons.view_list,
              'Everything',
              'Every medal and goal at once — a long list',
              () => [
                _weeklyGoal(),
                _yearlyGoal(),
                ..._seasonBadges(),
                for (final g in kGoals)
                  if (g.highestTier(_lifetime) != null) _badge(g.id),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

/// A seasoned reader: far enough up most ladders to show each tier colour.
const _lifetime = ReadingStats(
  booksFinished: 80,
  totalPagesRead: 26000,
  totalMinutes: 15600,
  totalSessions: 420,
  currentWeekStreak: 6,
  longestWeekStreak: 22,
  booksThisYear: 24,
  pagesThisYear: 7400,
  minutesThisYear: 4200,
  reviewsWritten: 30,
  ratedCount: 64,
  averageRating: 3.9,
  audiobooksFinished: 12,
  ebooksFinished: 20,
  physicalFinished: 48,
  maxBookPages: 960,
  maxSessionPages: 180,
  maxSessionMinutes: 245,
  maxSessionPph: 72,
  readingSince: null,
  authorsRead: 34,
  newAuthors: 34,
  rereadsFinished: 4,
  lateNights: 9,
  earlyStarts: 2,
  booksSetDown: 3,
);

/// The same reader's season so far.
const _season = ReadingStats(
  booksFinished: 9,
  totalPagesRead: 3100,
  totalMinutes: 2400,
  totalSessions: 48,
  currentWeekStreak: 6,
  longestWeekStreak: 6,
  booksThisYear: 9,
  pagesThisYear: 3100,
  minutesThisYear: 2400,
  reviewsWritten: 4,
  ratedCount: 8,
  averageRating: 4,
  audiobooksFinished: 2,
  ebooksFinished: 3,
  physicalFinished: 4,
  maxBookPages: 620,
  maxSessionPages: 180,
  maxSessionMinutes: 245,
  maxSessionPph: 72,
  readingSince: null,
  authorsRead: 7,
  newAuthors: 3,
);

Celebration _badge(String id) {
  final goal = kGoals.firstWhere((g) => g.id == id);
  final tier = goal.highestTier(_lifetime) ?? goal.tiers.first;
  return Celebration.badge(MilestoneUnlock(goal, tier), _lifetime);
}

/// Every season medal the sample season has reached, best first.
List<Celebration> _seasonBadges() {
  final season = Season.of(DateTime.now());
  return [
    for (final g in kSeasonGoals)
      if (g.highestTier(_season) case final tier?)
        Celebration.seasonBadge(MilestoneUnlock(g, tier), _season, season),
  ]..sort((a, b) => b.rank.compareTo(a.rank));
}

Celebration _weeklyGoal() =>
    _goal(GoalMetric.sessions, GoalPeriod.weekly, 5, 4);

Celebration _yearlyGoal() =>
    _goal(GoalMetric.booksFinished, GoalPeriod.yearly, 24, 3);

Celebration _goal(
  GoalMetric metric,
  GoalPeriod period,
  int target,
  int streak,
) {
  final now = DateTime.now();
  final start = period.startOf(now);
  final end = switch (period) {
    GoalPeriod.weekly => start.add(const Duration(days: 6)),
    GoalPeriod.monthly => DateTime(start.year, start.month + 1, 0),
    GoalPeriod.yearly => DateTime(start.year, 12, 31),
  };
  return Celebration.goal(
    GoalAchievement(
      Goal(
        id: 0,
        metric: metric,
        period: period,
        target: target,
        createdAt: start.toIso8601String(),
      ),
      PeriodProgress(
        periodStart: start,
        periodEnd: end,
        target: target,
        actual: target,
      ),
      streak,
    ),
  );
}
