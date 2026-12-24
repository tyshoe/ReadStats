import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/tap_area.dart';

/// A section title on the book page, with an optional link at the end
/// ("Edit", "All 12").
class DetailHeading extends StatelessWidget {
  final String title;
  final String? trailing;
  final VoidCallback? onTrailing;

  const DetailHeading(this.title, {super.key, this.trailing, this.onTrailing});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      // Room to tap the link, and the same height without one.
      constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const Spacer(),
          if (trailing != null)
            TapArea(
              alignment: Alignment.centerRight,
              child: Semantics(
                button: onTrailing != null,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: onTrailing,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          trailing!,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.accentText,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: theme.colorScheme.accentText,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The rounded card every book page section sits in.
class DetailCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  const DetailCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        container: true,
        button: onTap != null,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Puts [text] on the clipboard and says so: "ISBN copied".
Future<void> copyDetail(String what, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  AppSnackbar.show('$what copied');
}

/// Small formatters shared by the book page and its sections.
abstract final class DetailFormat {
  static DateTime? parse(Object? v) =>
      v is String ? DateTime.tryParse(v) : null;

  static int daysBetween(DateTime a, DateTime b) => DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  /// How many days a read took, counting the first and the last, as the yearly
  /// recap does: begun and finished on one day is one day.
  static int daysTaken(DateTime start, DateTime finish) {
    final days = daysBetween(start, finish);
    return days < 0 ? 1 : days + 1;
  }

  static String number(int n) => NumberFormat.decimalPattern().format(n);

  static String time(int minutes) {
    final h = minutes ~/ 60, m = minutes % 60;
    if (h == 0) return '${m}m';
    if (m == 0) return '${number(h)}h';
    return '${number(h)}h ${m}m';
  }
}
