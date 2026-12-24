import 'package:flutter/material.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_cover.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';

/// The recap's cover page: the month's books fanned out over a blur of the
/// one it is best remembered for, the month's name set large beneath them,
/// and one line that says what kind of month it was.
///
/// Drawn under the app bar and status bar; [topInset] is how much of it they
/// cover. The backdrop fades into the page so the chapters below continue it
/// rather than starting under a hard edge.
class RecapHero extends StatelessWidget {
  final MonthlyRecap recap;

  /// The small caps line over the month's name.
  final String overline;

  final String headline;

  /// The books to fan out, the one in the middle first. Up to five are drawn.
  final List<RecapBook> covers;

  /// The cover blurred behind everything, if the month has one.
  final String? backdropPath;

  final double topInset;

  /// Space either side on a tablet, where the backdrop spans the screen and
  /// the rest keeps to the page's column.
  final double gutter;

  /// Anchors the month picker under the month's name.
  final GlobalKey monthKey;
  final VoidCallback onMonthTap;

  /// Step a month back or forward; null at that end of the range.
  final VoidCallback? onOlder;
  final VoidCallback? onNewer;

  const RecapHero({
    super.key,
    required this.recap,
    required this.overline,
    required this.headline,
    required this.covers,
    required this.backdropPath,
    required this.topInset,
    this.gutter = 0,
    required this.monthKey,
    required this.onMonthTap,
    required this.onOlder,
    required this.onNewer,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Stack(
      // Full width for the column, or it shrinks to its widest line and sits
      // against the left edge.
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(child: RecapBackdrop(path: backdropPath)),
        Padding(
          padding: EdgeInsets.fromLTRB(8 + gutter, topInset + 8, 8 + gutter, 8),
          child: Column(
            children: [
              if (covers.isNotEmpty) ...[
                SizedBox(height: 172, child: RecapCoverFan(books: covers)),
                const SizedBox(height: 24),
              ] else
                const SizedBox(height: 32),
              Text(
                overline,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cs.accentText,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.8,
                ),
              ),
              const SizedBox(height: 6),
              // At the screen's edges rather than beside the name, so they stay
              // put as its length changes from month to month.
              Row(
                children: [
                  _buildStep(cs, older: true),
                  Expanded(
                    child: Center(
                      child: Semantics(
                        container: true,
                        button: true,
                        header: true,
                        hint: 'Picks another month',
                        child: InkWell(
                          key: monthKey,
                          onTap: onMonthTap,
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    recap.monthNameOnly,
                                    style: theme.textTheme.displayMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -1.5,
                                          height: 1.1,
                                          color: cs.onSurface,
                                        ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${recap.year}',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                  Icon(
                                    Icons.arrow_drop_down,
                                    size: 22,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  _buildStep(cs, older: false),
                ],
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  headline,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The same chevrons Sessions steps its calendar with.
  Widget _buildStep(ColorScheme cs, {required bool older}) => IconButton(
    tooltip: older ? 'Previous month' : 'Next month',
    icon: Icon(older ? Icons.chevron_left : Icons.chevron_right),
    iconSize: 28,
    color: cs.onSurfaceVariant,
    disabledColor: cs.onSurfaceVariant.withValues(alpha: 0.3),
    onPressed: older ? onOlder : onNewer,
  );
}
