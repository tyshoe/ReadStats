import 'package:flutter/material.dart';
import 'package:read_stats/ui/widgets/large_text.dart';

/// One line of the month's highlights.
class RecapHighlight {
  final String label;
  final String value;

  /// Opens what the line is about, like the day it names.
  final VoidCallback? onTap;

  const RecapHighlight(this.label, this.value, {this.onTap});
}

/// The month's smaller facts set like a book's contents page: the label, a
/// run of dots, the figure.
class RecapHighlights extends StatelessWidget {
  final List<RecapHighlight> items;

  const RecapHighlights({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Column(
      children: [
        for (final item in items)
          MergeSemantics(
            child: Semantics(
              button: item.onTap != null,
              child: InkWell(
                onTap: item.onTap,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: hasLargeText(context)
                      ? _stacked(theme, item)
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(item.label, style: theme.textTheme.bodyMedium),
                            const SizedBox(width: 6),
                            Expanded(
                              child: SizedBox(
                                height: 14,
                                child: CustomPaint(
                                  painter: _DotLeader(
                                    cs.onSurface.withValues(alpha: 0.3),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              item.value,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (item.onTap != null) ...[
                              const SizedBox(width: 2),
                              Icon(
                                Icons.chevron_right,
                                size: 16,
                                color: cs.onSurfaceVariant,
                              ),
                            ],
                          ],
                        ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// With large text the dots have no room between the two, so the figure
  /// goes under its label.
  Widget _stacked(ThemeData theme, RecapHighlight item) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(item.label, style: theme.textTheme.bodyMedium),
            Text(
              item.value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
      if (item.onTap != null)
        Icon(
          Icons.chevron_right,
          size: 16,
          color: theme.colorScheme.onSurfaceVariant,
        ),
    ],
  );
}

/// A row of dots along the baseline, from one edge to the other.
class _DotLeader extends CustomPainter {
  final Color color;

  const _DotLeader(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 5.0;
    final paint = Paint()..color = color;
    final y = size.height - 3;
    for (var x = 1.5; x < size.width; x += gap) {
      canvas.drawCircle(Offset(x, y), 1.1, paint);
    }
  }

  @override
  bool shouldRepaint(_DotLeader old) => old.color != color;
}
