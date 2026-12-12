import 'package:flutter/material.dart';

/// A job's steps as a checklist: those done ticked, the one under way
/// filling with its count beside it ("12 of 76"), the rest faint. Backing up
/// and restoring both show their steps this way.
class ProgressSteps extends StatelessWidget {
  final List<String> labels;

  /// The step under way, by index; [labels]' length once all are done.
  final int current;

  /// How far along the current step is, 0 to 1, or null when it can't be
  /// counted.
  final double? fraction;

  /// The current step's count in words.
  final String? detail;

  const ProgressSteps({
    super.key,
    required this.labels,
    required this.current,
    this.fraction,
    this.detail,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (i, label) in labels.indexed)
          _StepRow(
            label: label,
            state: i < current
                ? _StepState.done
                : i == current
                    ? _StepState.current
                    : _StepState.pending,
            fraction: i == current ? fraction : null,
            detail: i == current ? detail : null,
          ),
      ],
    );
  }
}

enum _StepState { done, current, pending }

class _StepRow extends StatelessWidget {
  final String label;
  final _StepState state;
  final double? fraction;
  final String? detail;

  const _StepRow({
    required this.label,
    required this.state,
    this.fraction,
    this.detail,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final pending = state == _StepState.pending;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 24,
            child: switch (state) {
              _StepState.done =>
                Icon(Icons.check_circle, color: colors.primary, size: 22),
              _StepState.current => Padding(
                  padding: const EdgeInsets.all(3),
                  child: CircularProgressIndicator(
                    value: fraction,
                    strokeWidth: 2.5,
                    backgroundColor: colors.onSurface.withValues(alpha: 0.1),
                  ),
                ),
              _StepState.pending => Icon(
                  Icons.circle,
                  size: 10,
                  color: colors.onSurfaceVariant.withValues(alpha: 0.4),
                ),
            },
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: pending ? colors.onSurfaceVariant : colors.onSurface,
                fontWeight: state == _StepState.current
                    ? FontWeight.w600
                    : FontWeight.normal,
              ),
            ),
          ),
          if (detail != null)
            Text(
              detail!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }
}
