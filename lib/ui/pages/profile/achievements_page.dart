import 'dart:math';

import 'package:flutter/material.dart';
import 'package:read_stats/domain/badges.dart';
import 'package:read_stats/domain/reading_stats.dart';
import 'package:read_stats/domain/seasons.dart';
import 'package:read_stats/ui/pages/profile/seasons_page.dart';
import 'package:read_stats/ui/pages/profile/widgets/goal_medals.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// Opens a medal's ladder, measured the way that medal is: a seasonal one
/// against its own [season], captioned with it, and a lifetime one against
/// everything.
void showMedalDetail(
  BuildContext context, {
  required ReadingGoal goal,
  required List<Map<String, dynamic>> books,
  required List<Map<String, dynamic>> sessions,
  required Color accent,
  Season? season,
}) {
  if (season == null) {
    GoalDetailSheet.show(
      context,
      goal: goal,
      stats: ReadingStats.from(books: books, sessions: sessions),
      accent: accent,
    );
    return;
  }
  GoalDetailSheet.show(
    context,
    goal: goal,
    stats: seasonStats(season, books, sessions),
    accent: accent,
    caption: season.name,
    ended: !season.contains(DateTime.now()),
  );
}

/// Every medal there is, in two tabs: the seasons, which start over four
/// times a year, and the lifetime wall, which only ever fills up.
///
/// Profile shows the latest few earned and the next one in reach; this is
/// where the full walls live.
class AchievementsPage extends StatelessWidget {
  final List<Map<String, dynamic>> books;
  final List<Map<String, dynamic>> sessions;
  final Color accent;

  const AchievementsPage({
    super.key,
    required this.books,
    required this.sessions,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final stats = ReadingStats.from(books: books, sessions: sessions);
    final bottom = 24 + MediaQuery.paddingOf(context).bottom;
    // A tablet wide enough shows two seasons to a row and more medals to a
    // line, each at about a phone's size.
    final twoColumns = PageFrame.twoColumns(context);
    final contentWidth = twoColumns
        ? PageFrame.maxTwoColumnWidth
        : PageFrame.maxPageWidth;
    final medalColumns = max(
      4,
      (min(MediaQuery.sizeOf(context).width, contentWidth) - 32) ~/ 120,
    );

    // The ladders, then the one-offs under a heading of their own: those
    // aren't climbed, so they shouldn't sit in the wall as if they were.
    Widget grid(List<ReadingGoal> goals) => GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: medalColumns,
            mainAxisSpacing: 12,
            crossAxisSpacing: 8,
            mainAxisExtent: 96,
          ),
          itemCount: goals.length,
          itemBuilder: (context, index) {
            final goal = goals[index];
            return GoalTile(
              goal: goal,
              stats: stats,
              accent: accent,
              onTap: () => GoalDetailSheet.show(
                context,
                goal: goal,
                stats: stats,
                accent: accent,
              ),
            );
          },
        );
    final ladders = [for (final g in kGoals) if (!g.isOneOff) g];
    final oneOffs = [for (final g in kGoals) if (g.isOneOff) g];
    final oneOffsEarned = oneOffs.where((g) => g.measure(stats) > 0).length;

    return DefaultTabController(
      animationDuration: reduceMotionOf(context) ? Duration.zero : null,
      length: 2,
      child: Scaffold(
        appBar: GutteredAppBar(
          maxWidth: contentWidth,
          child: AppBar(
          title: const Text('Achievements'),
          bottom: TabBar(
            indicatorColor: accent,
            labelColor: theme.colorScheme.accentText,
            dividerColor: theme.dividerColor.withAlpha(128),
            dividerHeight: .25,
            unselectedLabelColor: theme.colorScheme.mutedText,
            tabs: const [
              Tab(height: 40, text: 'Seasons'),
              Tab(height: 40, text: 'Lifetime'),
            ],
          ),
        ),
        ),
        body: PageFrame(
          maxWidth: contentWidth,
          child: TabBarView(
          children: [
            SeasonsList(books: books, sessions: sessions, accent: accent),
            ListView(
              padding: EdgeInsets.fromLTRB(16, 16, 16, bottom),
              children: [
                Text(
                  '${earnedMilestones(stats)} of $totalMilestones earned',
                  style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                ),
                const SizedBox(height: 16),
                grid(ladders),
                const SizedBox(height: 28),
                Row(
                  children: [
                    Semantics(
                      container: true,
                      header: true,
                      child: Text(
                        'Just for fun',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '$oneOffsEarned of ${oneOffs.length}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'One-offs with no levels, earned once.',
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
                const SizedBox(height: 12),
                grid(oneOffs),
              ],
            ),
          ],
        ),
      ),
    ),
    );
  }
}
