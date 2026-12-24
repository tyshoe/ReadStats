import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';

/// The month in three big figures, set straight on the page with hairlines
/// between them — no cards, so they read as the cover's subtitle rather than
/// as a dashboard.
///
/// Time, pages and sessions, with days read filling in for a month logged
/// without a timer or without page counts. Books finished have the headline,
/// the covers and a chapter of their own, and are few enough that a
/// percentage against last month says little, so they're only here when a
/// month has no sessions to count.
class RecapNumbers extends StatelessWidget {
  final MonthlyRecap recap;

  const RecapNumbers({super.key, required this.recap});

  /// A rise is green; a dip is plain grey, not red. A quieter month isn't a
  /// failure, and dwelling on a lapse is what makes readers give up.
  static const Color _rise = Color(0xFF2E9E5B);

  List<_Figure> get _figures {
    final r = recap;
    final count = NumberFormat('#,###');
    final books = r.booksFinishedCount;
    if (r.sessions == 0) {
      return [
        _Figure(
          '$books',
          books == 1 ? 'Book' : 'Books',
          books,
          r.previousBooksFinished,
        ),
      ];
    }
    return [
      if (r.minutes > 0)
        _Figure(
          MonthlyRecap.formatMinutes(r.minutes),
          'Read time',
          r.minutes,
          r.previousMinutes,
        ),
      if (r.pages > 0)
        _Figure(count.format(r.pages), 'Pages', r.pages, r.previousPages),
      _Figure(
        '${r.sessions}',
        r.sessions == 1 ? 'Session' : 'Sessions',
        r.sessions,
        r.previousSessions,
      ),
      _Figure(
        '${r.activeDays}',
        r.activeDays == 1 ? 'Day read' : 'Days read',
        r.activeDays,
        null,
      ),
    ].take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final figures = _figures;
    final through = recap.comparedThroughDay;

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            children: [
              for (var i = 0; i < figures.length; i++) ...[
                if (i > 0)
                  Container(
                    width: 1,
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    color: cs.outlineVariant,
                  ),
                Expanded(child: _buildFigure(theme, figures[i])),
              ],
            ],
          ),
        ),
        if (through != null) ...[
          const SizedBox(height: 12),
          Text(
            'Compared with ${recap.previousMonthName} 1–$through',
            style: theme.textTheme.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFigure(ThemeData theme, _Figure figure) {
    final cs = theme.colorScheme;
    final delta = figure.delta;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              figure.value,
              maxLines: 1,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            figure.label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 4),
          if (delta == null)
            Text(' ', style: theme.textTheme.labelSmall)
          else
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (delta != 0)
                    Icon(
                      delta > 0
                          ? Icons.arrow_upward_rounded
                          : Icons.arrow_downward_rounded,
                      size: 12,
                      color: delta > 0
                          ? cs.readable(_rise)
                          : cs.onSurfaceVariant,
                    ),
                  Text(
                    delta == 0
                        ? 'Same as ${recap.previousMonthName}'
                        : '${delta.abs()}% vs ${recap.previousMonthName}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: delta > 0
                          ? cs.readable(_rise)
                          : cs.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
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

class _Figure {
  final String value;
  final String label;
  final int current;

  /// The month before's figure, or null where there's nothing to compare.
  final int? previous;

  const _Figure(this.value, this.label, this.current, this.previous);

  /// Per cent change against the month before; null with nothing before.
  int? get delta {
    final p = previous;
    if (p == null || p == 0) return null;
    return ((current - p) / p * 100).round();
  }
}
