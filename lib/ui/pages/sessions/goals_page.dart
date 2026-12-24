import 'package:flutter/material.dart';
import 'package:read_stats/data/models/goal.dart';
import 'package:read_stats/data/repositories/goal_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/notification_service.dart';
import 'package:read_stats/ui/pages/sessions/widgets/goal_form_sheet.dart';
import 'package:read_stats/ui/pages/sessions/widgets/goal_history_sheet.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/goals_summary.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// Every goal, grouped by period, with its progress and history: where goals
/// are set, changed and deleted. Profile's goals summary opens here.
class GoalsPage extends StatefulWidget {
  final GoalRepository goalRepository;
  final SettingsViewModel settingsViewModel;

  const GoalsPage({
    super.key,
    required this.goalRepository,
    required this.settingsViewModel,
  });

  @override
  State<GoalsPage> createState() => _GoalsPageState();
}

class _GoalsPageState extends State<GoalsPage> {
  List<Goal> _goals = [];
  Map<int, PeriodProgress> _progressMap = {};
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('goals');
    _load();
  }

  Future<void> _load() async {
    final goals = await widget.goalRepository.getGoals();
    final progressMap = <int, PeriodProgress>{};
    for (final g in goals) {
      progressMap[g.id!] = await widget.goalRepository.getCurrentProgress(g);
    }
    if (mounted) {
      setState(() {
        _goals = goals;
        _progressMap = progressMap;
        _loaded = true;
      });
    }
  }

  Set<String> get _takenSlots =>
      _goals.map((g) => '${g.metric.dbValue}:${g.period.dbValue}').toSet();

  void _openAdd() {
    showGoalFormSheet(
      context: context,
      goalRepository: widget.goalRepository,
      accentColor: widget.settingsViewModel.accentColorNotifier.value,
      takenSlots: _takenSlots,
      onSaved: _load,
    );
  }

  void _openEdit(Goal goal) {
    showGoalFormSheet(
      context: context,
      goalRepository: widget.goalRepository,
      accentColor: widget.settingsViewModel.accentColorNotifier.value,
      existing: goal,
      onSaved: _load,
    );
  }

  Future<void> _confirmDelete(Goal goal) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Goal'),
        content: Text(
            'Delete your ${goal.period.label.toLowerCase()} ${goal.metric.label.toLowerCase()} goal?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Delete',
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.goalRepository.deleteGoal(goal.id!);
      AnalyticsService.instance
          .setHasGoal((await widget.goalRepository.getGoals()).isNotEmpty);
      // Deleting the last goal has to clear the check-in reminder, which has
      // nothing left to report.
      await NotificationService.instance.rescheduleAll();
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accentColor = widget.settingsViewModel.accentColorNotifier.value;

    final Widget body;
    if (!_loaded) {
      body = const SizedBox.shrink();
    } else if (_goals.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.flag, size: 48, color: scheme.onSurfaceVariant.withValues(alpha: 0.5)),
              const SizedBox(height: 12),
              Text('No goals yet', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                'Set a weekly, monthly or yearly target for books, pages, time or sessions.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        children: [
          for (final period in GoalPeriod.values)
            ...() {
              final group = _goals.where((g) => g.period == period).toList();
              if (group.isEmpty) return <Widget>[];
              return [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
                  child: Semantics(
                    header: true,
                    child: Text(
                      period.label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                for (final goal in group)
                  _GoalCard(
                    key: ValueKey(goal.id),
                    goal: goal,
                    progress: _progressMap[goal.id!],
                    accentColor: accentColor,
                    goalRepository: widget.goalRepository,
                    onEdit: () => _openEdit(goal),
                    onDelete: () => _confirmDelete(goal),
                  ),
              ];
            }(),
        ],
      );
    }

    return Scaffold(
      appBar: GutteredAppBar(
        child: AppBar(
        title: const Text('Goals'),
        backgroundColor: theme.scaffoldBackgroundColor,
        scrolledUnderElevation: 0,
      ),
      ),
      body: PageFrame(child: body),
      floatingActionButton: FloatingActionButton(
        heroTag: 'goals_fab',
        backgroundColor: accentColor,
        onPressed: _openAdd,
        tooltip: 'New goal',
        child: Icon(Icons.add, color: scheme.onPrimary),
      ),
    );
  }
}

class _GoalCard extends StatefulWidget {
  final Goal goal;
  final PeriodProgress? progress;
  final Color accentColor;
  final GoalRepository goalRepository;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _GoalCard({
    super.key,
    required this.goal,
    required this.progress,
    required this.accentColor,
    required this.goalRepository,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_GoalCard> createState() => _GoalCardState();
}

class _GoalCardState extends State<_GoalCard> {
  bool _expanded = false;
  List<PeriodProgress>? _history;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void didUpdateWidget(covariant _GoalCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.goal.target != widget.goal.target) _loadHistory();
  }

  Future<void> _loadHistory() async {
    final raw = await widget.goalRepository.getHistory(widget.goal);
    if (mounted) setState(() => _history = raw.reversed.toList());
  }

  bool get _useSegments =>
      (widget.goal.metric == GoalMetric.sessions ||
          widget.goal.metric == GoalMetric.booksFinished) &&
      widget.goal.target <= 12;

  /// Whole days left in the current period, today included.
  String _timeLeft() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final end = switch (widget.goal.period) {
      GoalPeriod.weekly => widget.goal.period.startOf(now).add(const Duration(days: 7)),
      GoalPeriod.monthly => DateTime(now.year, now.month + 1),
      GoalPeriod.yearly => DateTime(now.year + 1),
    };
    final days = DateTime.utc(end.year, end.month, end.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays;
    return days <= 1 ? 'Last day' : '$days days left';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final p = widget.progress;
    final met = p?.met ?? false;
    final completionColor = goalCompletionColor(widget.accentColor);
    final barColor = met ? completionColor : widget.accentColor;
    final history = _history;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          expanded: _expanded,
          child: InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 14),
                        child: GoalBadge(
                          metric: widget.goal.metric,
                          color: met ? completionColor : widget.accentColor,
                        ),
                      ),
                      Expanded(
                        child: EndsRow(
                        start: Text(
                          widget.goal.metric.label,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      end: !met ? const SizedBox() :
                        Container(
                          padding: const EdgeInsets.fromLTRB(6, 2, 8, 2),
                          decoration: BoxDecoration(
                            color: completionColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check,
                                size: 14,
                                color: theme.colorScheme.readable(
                                  completionColor,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'Complete',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.readable(
                                    completionColor,
                                  ),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'edit') widget.onEdit();
                          if (v == 'delete') widget.onDelete();
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit target')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                        icon: Icon(Icons.more_vert, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (p != null)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    text: widget.goal.metric
                                        .cardDisplay(p.actual),
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                    children: [
                                      TextSpan(
                                        text:
                                            ' / ${widget.goal.metric.cardDisplay(p.target)}',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (!met)
                                Text(
                                  _timeLeft(),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        const SizedBox(height: 10),
                        GoalBar(
                          actual: p?.actual ?? 0,
                          target: widget.goal.target,
                          color: barColor,
                          completionColor: completionColor,
                          height: 8,
                          segmented: _useSegments,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Text(
                              history == null || history.isEmpty
                                  ? 'History'
                                  : 'Last ${history.length} ${switch (widget.goal.period) {
                                      GoalPeriod.weekly => 'weeks',
                                      GoalPeriod.monthly => 'months',
                                      GoalPeriod.yearly => 'years',
                                    }}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const Spacer(),
                            AnimatedRotation(
                              turns: _expanded ? 0.5 : 0.0,
                              duration: motionDuration(context, const Duration(milliseconds: 200)),
                              child: Icon(
                                Icons.expand_more,
                                size: 20,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        AnimatedSize(
                          duration: motionDuration(context, const Duration(milliseconds: 250)),
                          curve: Curves.easeInOut,
                          alignment: Alignment.topCenter,
                          child: !_expanded
                              ? const SizedBox(width: double.infinity)
                              : Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: history == null
                                      ? const Center(
                                          child: Padding(
                                            padding: EdgeInsets.symmetric(vertical: 16),
                                            child: CircularProgressIndicator(),
                                          ),
                                        )
                                      : history.isEmpty
                                          ? Padding(
                                              padding: const EdgeInsets.symmetric(vertical: 16),
                                              child: Center(
                                                child: Text(
                                                  'No history yet',
                                                  style: theme.textTheme.bodyMedium?.copyWith(
                                                    color: scheme.onSurfaceVariant,
                                                  ),
                                                ),
                                              ),
                                            )
                                          : GoalHistoryChart(
                                              periods: history,
                                              accentColor: widget.accentColor,
                                              goalPeriod: widget.goal.period,
                                              goalMetric: widget.goal.metric,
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
        ),
      ),
    );
  }
}
