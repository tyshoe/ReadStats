import 'package:flutter/material.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_cover.dart';
import 'package:read_stats/ui/widgets/large_text.dart';

/// Back or forward a month from the foot of the recap: an arrow on the side
/// it leads to, the month's name, and one of its covers on the inner side
/// with a wash of its colours behind it. A month with no books is the plain
/// button.
class RecapMonthButton extends StatelessWidget {
  final MonthlyRecap recap;

  /// Back in time, with the arrow on the left; otherwise forward, on the
  /// right.
  final bool older;

  /// Names the year too, for a step that crosses into another one.
  final bool showYear;

  final VoidCallback onTap;

  const RecapMonthButton({
    super.key,
    required this.recap,
    required this.older,
    required this.showYear,
    required this.onTap,
  });

  /// The first of the month's cover books with art, else the first of them.
  RecapBook? get _book {
    final books = recap.coverBooks;
    for (final book in books) {
      if (book.coverPath?.isNotEmpty ?? false) return book;
    }
    return books.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final book = _book;
    // Outer edge first; laid out right to left for the forward button.
    final content = [
      Icon(
        older ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
        size: 20,
        color: cs.primary,
      ),
      const SizedBox(width: 8),
      Expanded(child: _buildName(context)),
      // With large text the name needs the room.
      if (book != null && !hasLargeText(context)) ...[
        const SizedBox(width: 6),
        Transform.rotate(
          angle: older ? 0.1 : -0.1,
          child: RecapCover(book: book, width: 38, radius: 4, shadow: true),
        ),
      ],
    ];

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(
            child: book == null
                ? ColoredBox(color: cs.surfaceContainer)
                : RecapBackdrop(
                    path: book.coverPath,
                    edges: TileMode.clamp,
                    // Solid behind the name, clearing towards the cover.
                    fade: LinearGradient(
                      begin: older
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      end: older ? Alignment.centerRight : Alignment.centerLeft,
                      colors: [
                        cs.surfaceContainer,
                        cs.surfaceContainer.withValues(alpha: 0.85),
                        cs.surfaceContainer.withValues(alpha: 0.35),
                      ],
                      stops: const [0.2, 0.6, 1],
                    ),
                  ),
          ),
          Material(
            type: MaterialType.transparency,
            child: Semantics(
              container: true,
              button: true,
              child: InkWell(
                onTap: onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 72),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      children: older ? content : content.reversed.toList(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildName(BuildContext context) {
    final theme = Theme.of(context);
    final label = older ? 'Previous' : 'Next';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: older
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(
          showYear ? '$label · ${recap.year}' : label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            recap.monthNameOnly,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
