import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:read_stats/data/models/goal.dart';
import 'package:read_stats/data/repositories/goal_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/goal_achievement_service.dart';
import 'package:read_stats/data/services/notification_service.dart';
import 'package:read_stats/ui/widgets/field_decoration.dart';
import 'package:read_stats/ui/widgets/goals_summary.dart';

Future<void> showGoalFormSheet({
  required BuildContext context,
  required GoalRepository goalRepository,
  required Color accentColor,
  required VoidCallback onSaved,
  Goal? existing,
  Set<String> takenSlots = const {},
}) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) => _GoalFormSheet(
      goalRepository: goalRepository,
      accentColor: accentColor,
      onSaved: onSaved,
      existing: existing,
      takenSlots: takenSlots,
    ),
  );
}

class _GoalFormSheet extends StatefulWidget {
  final GoalRepository goalRepository;
  final Color accentColor;
  final VoidCallback onSaved;
  final Goal? existing;
  final Set<String> takenSlots;

  const _GoalFormSheet({
    required this.goalRepository,
    required this.accentColor,
    required this.onSaved,
    required this.takenSlots,
    this.existing,
  });

  @override
  State<_GoalFormSheet> createState() => _GoalFormSheetState();
}

class _GoalFormSheetState extends State<_GoalFormSheet> {
  GoalMetric? _metric;
  GoalPeriod? _period;
  final TextEditingController _targetController = TextEditingController();
  final TextEditingController _hoursController = TextEditingController();
  final TextEditingController _minutesController = TextEditingController();
  bool _saving = false;

  bool get _isEditing => widget.existing != null;
  bool get _isTimeMetric => _metric == GoalMetric.timeReading;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      _metric = widget.existing!.metric;
      _period = widget.existing!.period;
      final target = widget.existing!.target;
      if (_metric == GoalMetric.timeReading) {
        _hoursController.text = (target ~/ 60).toString();
        _minutesController.text = (target % 60).toString();
      } else {
        _targetController.text = target.toString();
      }
    } else {
      _period = GoalPeriod.weekly;
    }
  }

  @override
  void dispose() {
    _targetController.dispose();
    _hoursController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  bool get _slotTaken {
    if (_isEditing || _metric == null || _period == null) return false;
    return widget.takenSlots.contains('${_metric!.dbValue}:${_period!.dbValue}');
  }

  bool get _canSave {
    if (_saving || _slotTaken || _period == null || _metric == null) return false;
    if (_isTimeMetric) {
      final h = int.tryParse(_hoursController.text) ?? 0;
      final m = int.tryParse(_minutesController.text) ?? 0;
      return h * 60 + m > 0;
    }
    // A target of 0 is no goal: the button stays off rather than doing
    // nothing when tapped.
    return (int.tryParse(_targetController.text) ?? 0) > 0;
  }

  bool _isTaken(GoalMetric m) =>
      !_isEditing &&
      _period != null &&
      widget.takenSlots.contains('${m.dbValue}:${_period!.dbValue}');


  Future<void> _save() async {
    final int? target;
    if (_isTimeMetric) {
      final h = int.tryParse(_hoursController.text) ?? 0;
      final m = int.tryParse(_minutesController.text) ?? 0;
      target = h * 60 + m;
    } else {
      target = int.tryParse(_targetController.text);
    }
    if (target == null || target <= 0) return;
    if (_slotTaken) return;

    setState(() => _saving = true);
    try {
      if (_isEditing) {
        await widget.goalRepository.updateTarget(widget.existing!, target);
      } else {
        final goal = await widget.goalRepository
            .createGoal(_metric!, _period!, target);
        AnalyticsService.instance
            .goalCreated(metric: _metric!.name, period: _period!.name);
        // A goal already met when it's set isn't celebrated; one met later is.
        await GoalAchievementService.adopt(
          goal,
          await widget.goalRepository.getCurrentProgress(goal),
        );
      }
      // The goal check-in reminder quotes these targets, and nothing else here
      // touches books or sessions — so it has to be told directly.
      await NotificationService.instance.rescheduleAll();
      widget.onSaved();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }


  /// One choice in a row of them, filled like the View sheet's controls:
  /// the accent's container when picked; dimmed, and not tappable, when that
  /// goal is already set.
  Widget _choice({
    required String label,
    IconData? icon,
    required bool selected,
    required bool taken,
    required VoidCallback onTap,
    required ThemeData theme,
  }) {
    final cs = theme.colorScheme;
    final ink = selected ? cs.onPrimaryContainer : cs.onSurfaceVariant;
    return Opacity(
      opacity: taken ? 0.38 : 1,
      child: Material(
        color: selected ? cs.primaryContainer : cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          enabled: !taken,
          selected: selected,
          child: InkWell(
            onTap: taken ? null : onTap,
            child: SizedBox(
              height: kMinInteractiveDimension,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18, color: ink),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      taken ? '$label · set' : label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: selected ? ink : cs.onSurface,
                        fontWeight: selected ? FontWeight.w600 : null,
                      ),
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

  Widget _label(String text, ThemeData theme) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final keyboardBottom = MediaQuery.of(context).viewInsets.bottom;
    final existing = widget.existing;

    void selectMetric(GoalMetric m) => setState(() {
          _metric = m;
          _targetController.clear();
          _hoursController.text = '0';
          _minutesController.text = '0';
        });

    Widget numberField(
      TextEditingController controller,
      String? label, {
      ValueChanged<String>? onChanged,
    }) =>
        TextField(
          controller: controller,
          enabled: _metric != null,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: onChanged ?? (_) => setState(() {}),
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          decoration: filledFieldDecoration(theme).copyWith(
            labelText: label,
            disabledBorder: UnderlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardBottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 14),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurfaceVariant.withAlpha(80),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Semantics(
                header: true,
                child: Text(
                  _isEditing ? 'Edit goal' : 'New goal',
                  style: theme.textTheme.titleLarge,
                ),
              ),
            ),
            Divider(height: 1, thickness: 1, color: cs.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Editing changes only the target: the goal itself shows as
                  // it does everywhere, not as pickers that can't be picked.
                  if (existing != null) ...[
                    Row(
                      children: [
                        GoalBadge(
                          metric: existing.metric,
                          color: widget.accentColor,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                existing.metric.label,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                existing.period.label,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                  ] else ...[
                    _label('How often', theme),
                    Row(
                      children: [
                        for (final (i, p) in GoalPeriod.values.indexed) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(
                            child: _choice(
                              label: p.label,
                              selected: p == _period,
                              taken: false,
                              onTap: () => setState(() {
                                _period = p;
                                if (_metric != null && _isTaken(_metric!)) {
                                  _metric = null;
                                }
                              }),
                              theme: theme,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 20),
                    _label('What to count', theme),
                    // Two by two, each with the icon its goal wears.
                    for (final pair in [
                      GoalMetric.values.sublist(0, 2),
                      GoalMetric.values.sublist(2, 4),
                    ]) ...[
                      Row(
                        children: [
                          for (final (i, m) in pair.indexed) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(
                              child: _choice(
                                label: m.label,
                                icon: goalMetricIcon(m),
                                selected: m == _metric,
                                taken: _isTaken(m),
                                onTap: () => selectMetric(m),
                                theme: theme,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 12),
                  ],
                  _label('Target', theme),
                  if (_isTimeMetric)
                    Row(
                      children: [
                        Expanded(child: numberField(_hoursController, 'Hours')),
                        const SizedBox(width: 8),
                        Expanded(
                          child: numberField(
                            _minutesController,
                            'Minutes',
                            onChanged: (v) {
                              final val = int.tryParse(v);
                              if (val != null && val > 59) {
                                _minutesController.text = '59';
                              }
                              setState(() {});
                            },
                          ),
                        ),
                      ],
                    )
                  else
                    numberField(
                      _targetController,
                      switch (_metric) {
                        GoalMetric.pagesRead => 'Pages',
                        GoalMetric.sessions => 'Sessions',
                        GoalMetric.booksFinished => 'Books',
                        _ => 'Pick what to count first',
                      },
                    ),
                ],
              ),
            ),
            // The house form button: full width at the foot, off until the
            // goal is complete.
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                child: FilledButton(
                  onPressed: _canSave ? _save : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: _saving
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: cs.onPrimary,
                          ),
                        )
                      : Text(_isEditing ? 'Save' : 'Set goal'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
