import 'package:flutter/material.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/large_text.dart';

/// One chapter of the recap: a numbered heading run out to a hairline, then
/// its content. The numbers count only the chapters a month has, so a month
/// without goals still reads 01, 02, 03.
class RecapSection extends StatelessWidget {
  final int number;
  final String title;

  /// A short figure at the end of the rule, like a count.
  final String? trailing;

  final Widget child;

  /// Content that runs closer to the screen's edges than the heading, like
  /// the calendar, which wants every pixel of width.
  final EdgeInsets contentPadding;

  const RecapSection({
    super.key,
    required this.number,
    required this.title,
    required this.child,
    this.trailing,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 20),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final label = theme.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: 1.4,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              ExcludeSemantics(
                child: Text(
                  number.toString().padLeft(2, '0'),
                  style: label?.copyWith(color: cs.accentText),
                ),
              ),
              const SizedBox(width: 10),
              // The rule gives way to the title where both don't fit.
              Flexible(
                flex: hasLargeText(context) ? 1 : 0,
                fit: hasLargeText(context) ? FlexFit.tight : FlexFit.loose,
                child: Semantics(
                  container: true,
                  header: true,
                  child: Text(
                    title.toUpperCase(),
                    semanticsLabel: title,
                    style: label?.copyWith(color: cs.onSurface),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              if (!hasLargeText(context))
                Expanded(child: Container(height: 1, color: cs.outlineVariant)),
              if (trailing != null) ...[
                const SizedBox(width: 12),
                Text(
                  trailing!,
                  style: label?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Padding(padding: contentPadding, child: child),
      ],
    );
  }
}
